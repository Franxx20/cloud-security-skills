# Escalation and exfiltration paths

Each action name below was found in the AWS Service Authorization Reference for its service. The combinations are widely documented patterns of privilege escalation in AWS; they are not an official AWS list, and this file is not exhaustive. Report a path only when the principal holds every listed action on resources that make it work, and name what would block it.

For every path ask three questions: does the principal hold all the actions, is there a `Condition` that blocks it (for example `iam:PassedToService`), and does a boundary, SCP or explicit `Deny` stop it.

## Self-escalation through IAM

| Pattern | Actions needed | Effect |
|---|---|---|
| New policy version | `iam:CreatePolicyVersion` on a policy the principal already uses (with `--set-as-default`) | Rewrites its own permissions. `iam:SetDefaultPolicyVersion` alone can switch to an older, broader version. |
| Attach a policy | `iam:AttachUserPolicy`, `iam:AttachGroupPolicy` or `iam:AttachRolePolicy` | Attaches an administrator policy to itself or a principal it controls. |
| Write an inline policy | `iam:PutUserPolicy`, `iam:PutGroupPolicy` or `iam:PutRolePolicy` | Same effect without a managed policy. |
| Join a group | `iam:AddUserToGroup` | Inherits the group's permissions. |
| Edit a trust policy | `iam:UpdateAssumeRolePolicy` | Lets the attacker's principal assume a privileged role. |
| Remove a boundary | `iam:DeleteUserPermissionsBoundary` or `iam:DeleteRolePermissionsBoundary`; also `iam:PutUserPermissionsBoundary` / `iam:PutRolePermissionsBoundary` to replace it | Lifts the cap on a principal. |

## Taking over another principal

| Pattern | Actions needed | Effect |
|---|---|---|
| Mint a key | `iam:CreateAccessKey` on another user | Long-term credentials as that user. |
| Set a console password | `iam:CreateLoginProfile`, or `iam:UpdateLoginProfile` for a user who already has one | Console access as that user. |
| Assume a role | `sts:AssumeRole` on a broad `Resource` (for example `*` or a wildcard role path) where target trust policies allow it | Moves into a more privileged role. Check each target's trust policy. |

## Passing a role to a service

`iam:PassRole` on its own does nothing; it becomes escalation when combined with an action that lets a service use the role.

| Service | Extra actions | Effect |
|---|---|---|
| EC2 | `ec2:RunInstances` | Starts an instance with a privileged instance profile; code on the instance reads the role credentials. |
| Lambda | `lambda:CreateFunction` plus `lambda:InvokeFunction` (or an event source such as `lambda:CreateEventSourceMapping`) | Runs attacker code as the passed role. |
| CloudFormation | `cloudformation:CreateStack` (also `UpdateStack`, `CreateChangeSet` with `ExecuteChangeSet`) | A stack service role creates arbitrary resources with the role's permissions. |
| Glue | `glue:CreateDevEndpoint` or `glue:UpdateDevEndpoint` | Interactive access running as the passed role. |
| CodeBuild | `codebuild:CreateProject` or `codebuild:UpdateProject` plus `codebuild:StartBuild` | Build commands run as the project's service role. |

Mitigation to look for: `iam:PassRole` limited to named role ARNs and to `iam:PassedToService`; the target roles' trust policies; and a boundary on the roles that may be passed.

## Changing code or configuration that already runs privileged

- `lambda:UpdateFunctionCode` or `lambda:UpdateFunctionConfiguration` on a function whose execution role is more privileged than the caller. No `PassRole` is needed.
- `lambda:PublishLayerVersion` combined with the ability to update a privileged function's layers.
- `ssm:SendCommand` or `ssm:StartSession` on instances whose instance profile is privileged; `ec2-instance-connect:SendSSHPublicKey` for instances that accept it.
- `ec2:ModifyInstanceAttribute` (user data) on a stopped instance with a privileged profile, together with `ec2:StopInstances` and a start permission.

## Exfiltration-prone permissions (no conditions)

- `s3:GetObject` or `s3:*` on `arn:aws:s3:::*`; `s3:PutBucketPolicy`, `s3:PutBucketAcl`, `s3:PutBucketPublicAccessBlock` (changes who else can read).
- `kms:Decrypt` or `kms:*` on `*`.
- `secretsmanager:GetSecretValue` and `ssm:GetParameter*` with decryption on `*`.
- `ec2:CreateSnapshot` with `ec2:ModifySnapshotAttribute`, and `rds:ModifyDBSnapshotAttribute`, which share data with another account.
- `ec2:GetPasswordData` for Windows instances.
- `sts:AssumeRole` on `*`.

## How to report a path

```
Path: <name>
Held: <action list, each with the statement it came from>
Missing / blocking: <condition, boundary, deny, trust policy, or "none found">
Severity: <word> because <fact>
```

A path that depends on a policy you did not receive is "could not assess" with the missing input named.
