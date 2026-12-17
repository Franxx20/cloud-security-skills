# Scenario playbooks

Evidence queries are read-only. Containment options are written for a human to approve and are **never run by this skill**. Placeholders: `PROFILE`, `REGION`, account `111122223333`, user `example-user`, key `AKIAEXAMPLEEXAMPLE00`, instance `i-0123456789abcdef0`, bucket `example-bucket`. Every command and flag below was checked against local `aws <service> <command> help` output (AWS CLI v2). Behaviours that depend on the account's configuration are marked.

## Contents

1. Common evidence limits
2. Exposed or leaked access key
3. Suspicious IAM activity
4. Public S3 exposure
5. Compromised EC2 instance
6. Unusual API activity or region
7. GuardDuty finding follow-up
8. Containment option catalogue

## 1. Common evidence limits

- `cloudtrail lookup-events` returns management events for the last 90 days, for the one region queried, with one lookup attribute per call. Valid keys: `EventId`, `EventName`, `ReadOnly`, `Username`, `ResourceType`, `ResourceName`, `EventSource`, `AccessKeyId`. Always pass `--start-time` and `--end-time`. Data events (S3 object access, Lambda invocations) are not returned.
- IAM and other global-service events may not appear in the region you expect. If an IAM event is missing, repeat the lookup in `us-east-1` (unverified; confirm against the account's trail configuration).
- Check that logging was on: `aws cloudtrail describe-trails` and `aws cloudtrail get-trail-status --name TRAIL` (`IsLogging`, `LatestDeliveryError`), and `aws cloudtrail get-event-selectors --trail-name TRAIL` to see whether data events are recorded. Record any gap in the timeline.
- To read one event in full: `aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventId,AttributeValue=EVENT-ID --query 'Events[0].CloudTrailEvent' --output text`.
- Querying a trail's S3 bucket or CloudTrail Lake starts query executions (Athena, `cloudtrail start-query`) and may be billed; name the source and window and ask first.

## 2. Exposed or leaked access key

Questions: whose key, when created, what has it done, from where, and what could it do.

```
aws iam list-access-keys --profile PROFILE --user-name example-user
aws iam get-access-key-last-used --profile PROFILE --access-key-id AKIAEXAMPLEEXAMPLE00
aws cloudtrail lookup-events --profile PROFILE --region REGION \
  --lookup-attributes AttributeKey=AccessKeyId,AttributeValue=AKIAEXAMPLEEXAMPLE00 \
  --start-time 2026-12-01T00:00:00Z --end-time 2026-12-08T00:00:00Z --max-items 50 \
  --query 'Events[].[EventTime,EventName,EventSource,Username]' --output table
aws guardduty list-findings --profile PROFILE --region REGION --detector-id DETECTOR-ID \
  --finding-criteria '{"Criterion":{"resource.accessKeyDetails.accessKeyId":{"Eq":["AKIAEXAMPLEEXAMPLE00"]}}}'
aws iam list-attached-user-policies --profile PROFILE --user-name example-user
aws iam list-user-policies --profile PROFILE --user-name example-user
aws iam list-groups-for-user --profile PROFILE --user-name example-user
```

Read in each event: `sourceIPAddress`, `userAgent`, `errorCode`, and whether the key then called `AssumeRole`, `GetSessionToken`, `CreateAccessKey`, `CreateUser`, `AttachUserPolicy`, `PutUserPolicy`: new credentials and new access mean the key is not the only thing to contain. Repeat the lookup in each region where activity is plausible. Use `iam-policy-review` to decide what the key could do. Interest points: calls from IPs or user agents never seen for this user, calls in unusual regions, discovery calls (`List*`, `Describe*`, `GetCallerIdentity`) in bursts, `errorCode: AccessDenied` runs that show probing.

Containment options: deactivate the key (catalogue A1); deny-all on the user (A2); revoke role sessions if it assumed roles (A3). Record last-used data first.

## 3. Suspicious IAM activity

Questions: which identities or permissions were created or changed, by whom, from where.

```
aws cloudtrail lookup-events --profile PROFILE --region REGION \
  --lookup-attributes AttributeKey=EventName,AttributeValue=CreateUser \
  --start-time 2026-12-01T00:00:00Z --end-time 2026-12-08T00:00:00Z
```

Repeat with `EventName` set to each of `CreateAccessKey`, `CreateLoginProfile`, `UpdateLoginProfile`, `AttachUserPolicy`, `AttachRolePolicy`, `PutUserPolicy`, `PutRolePolicy`, `CreatePolicyVersion`, `SetDefaultPolicyVersion`, `UpdateAssumeRolePolicy`, `AddUserToGroup`, `CreateRole`. Then, for a suspect principal: the user's keys, MFA devices and console password state.

```
aws iam get-user --profile PROFILE --user-name example-user
aws iam list-access-keys --profile PROFILE --user-name example-user
aws iam list-mfa-devices --profile PROFILE --user-name example-user
aws iam get-login-profile --profile PROFILE --user-name example-user
```

`get-login-profile` returns an error when the user has no console password; that is a result. For console logins without MFA, look up `EventName=ConsoleLogin` and read `additionalEventData.MFAUsed` and `responseElements.ConsoleLogin` in each record (sign-in events are described in the CloudTrail console sign-in event reference); a federated sign-in may not show MFA at the AWS side, so check the identity provider before concluding.

Containment options: A1, A2, A3, A4 (remove console password, irreversible), and reversal of the specific change through a human-approved path. Do not delete the created user or key before it has been recorded.

## 4. Public S3 exposure

Questions: is it public now, since when, and was it accessed.

```
aws s3api get-public-access-block --profile PROFILE --bucket example-bucket --expected-bucket-owner 111122223333
aws s3control get-public-access-block --profile PROFILE --region REGION --account-id 111122223333
aws s3api get-bucket-policy-status --profile PROFILE --bucket example-bucket --expected-bucket-owner 111122223333
aws s3api get-bucket-policy --profile PROFILE --bucket example-bucket --query Policy --output text
aws s3api get-bucket-acl --profile PROFILE --bucket example-bucket
aws s3api get-bucket-logging --profile PROFILE --bucket example-bucket
aws cloudtrail lookup-events --profile PROFILE --region REGION \
  --lookup-attributes AttributeKey=ResourceName,AttributeValue=example-bucket \
  --start-time 2026-12-01T00:00:00Z --end-time 2026-12-08T00:00:00Z
```

Read: Block Public Access at bucket and account level (an error means "not configured"), `PolicyStatus.IsPublic`, ACL grants to the `AllUsers` or `AuthenticatedUsers` groups. When did the exposure start: look for `PutBucketPolicy`, `PutBucketAcl`, `PutBucketPublicAccessBlock`, `DeleteBucketPublicAccessBlock` events on the bucket. Was it accessed: object reads are data events, recorded only if the trail has S3 data events selected (`get-event-selectors`) or in S3 server access logs if `get-bucket-logging` shows logging enabled. If neither exists, "no evidence of access" is not "no access"; state it as unknown. Do not read objects.

Containment options: restore Block Public Access (A5), after saving the current configuration.

## 5. Compromised EC2 instance

Questions: what is the instance, what role does it hold, what has that role done, where does it connect.

```
aws ec2 describe-instances --profile PROFILE --region REGION --instance-ids i-0123456789abcdef0 \
  --query 'Reservations[].Instances[].[InstanceId,State.Name,LaunchTime,IamInstanceProfile.Arn,MetadataOptions.HttpTokens,PublicIpAddress,SecurityGroups[].GroupId,BlockDeviceMappings[].Ebs.VolumeId]'
aws ec2 describe-iam-instance-profile-associations --profile PROFILE --region REGION \
  --filters Name=instance-id,Values=i-0123456789abcdef0
aws ec2 describe-network-interfaces --profile PROFILE --region REGION \
  --filters Name=attachment.instance-id,Values=i-0123456789abcdef0
aws ec2 describe-volumes --profile PROFILE --region REGION \
  --filters Name=attachment.instance-id,Values=i-0123456789abcdef0
aws ssm describe-instance-information --profile PROFILE --region REGION
aws guardduty list-findings --profile PROFILE --region REGION --detector-id DETECTOR-ID \
  --finding-criteria '{"Criterion":{"resource.instanceDetails.instanceId":{"Eq":["i-0123456789abcdef0"]}}}'
aws ec2 describe-flow-logs --profile PROFILE --region REGION
```

`HttpTokens` set to `optional` means the instance accepts the older metadata service version, which makes stolen role credentials easier; `required` means the token-based version only. Role credentials from the instance are used by a session whose name is typically the instance ID; look up CloudTrail events for the role (`AttributeKey=Username`, `AttributeValue=i-0123456789abcdef0` is a reasonable first try; unverified for every case) and look for use from IP addresses outside the VPC, which GuardDuty also reports as instance credential exfiltration findings (finding types in section 7). Preserve before acting: volume IDs for snapshots, console output and logs the human can export. Memory is not captured by snapshots.

Containment options: snapshot volumes (A6), isolate with a no-rules security group (A7), detach the instance profile (A8) plus revoke role sessions (A3), stop the instance (A9, last resort for evidence).

## 6. Unusual API activity or region

```
aws ec2 describe-regions --profile PROFILE --all-regions \
  --query 'Regions[].[RegionName,OptInStatus]' --output table
aws cloudtrail lookup-events --profile PROFILE --region REGION \
  --lookup-attributes AttributeKey=ReadOnly,AttributeValue=false \
  --start-time 2026-12-01T00:00:00Z --end-time 2026-12-02T00:00:00Z --max-items 50 \
  --query 'Events[].[EventTime,EventName,EventSource,Username]' --output table
```

Run the second command per region of interest (the lookup is per region); write activity in a region the organisation does not use is the lead. Pivot on the actor with `Username` or `AccessKeyId`. Check for resources that suggest abuse: instances launched in unused regions (`aws ec2 describe-instances --region REGION`), new roles, new keys. Check `describe-trails` to see whether a multi-region trail exists; without it the other regions may have no durable record.

Containment options: A1 to A3 for the actor; resource-level containment depends on what was created and is a decision for the lead.

## 7. GuardDuty finding follow-up

```
aws guardduty list-detectors --profile PROFILE --region REGION
aws guardduty list-findings --profile PROFILE --region REGION --detector-id DETECTOR-ID \
  --finding-criteria '{"Criterion":{"service.archived":{"Eq":["false"]},"severity":{"Gte":7}}}' \
  --sort-criteria '{"AttributeName":"updatedAt","OrderBy":"DESC"}' --max-items 20
aws guardduty get-findings --profile PROFILE --region REGION --detector-id DETECTOR-ID \
  --finding-ids FINDING-ID
```

Read `Type`, `Severity`, `Resource` (type and identifiers), `Service.Action` (the API call, port or DNS request, and remote IP details), `Service.EventFirstSeen` and `Service.EventLastSeen`, and `Service.Count`. Types seen in this playbook that exist in the GuardDuty finding reference: `UnauthorizedAccess:IAMUser/InstanceCredentialExfiltration.OutsideAWS`, `UnauthorizedAccess:IAMUser/InstanceCredentialExfiltration.InsideAWS`, `Stealth:IAMUser/CloudTrailLoggingDisabled`, `Policy:IAMUser/RootCredentialUsage`, `UnauthorizedAccess:IAMUser/ConsoleLoginSuccess.B`, `Policy:S3/BucketAnonymousAccessGranted`, `Policy:S3/BucketBlockPublicAccessDisabled`, `Exfiltration:S3/AnomalousBehavior`, `UnauthorizedAccess:EC2/SSHBruteForce`, `Recon:EC2/PortProbeUnprotectedPort`. A finding is a lead with GuardDuty's own confidence; confirm against CloudTrail before stating a fact. GuardDuty is per region and findings may be archived; check `service.archived` both ways. A GuardDuty finding's severity is a vendor number; do not reuse it as incident severity.

## 8. Containment option catalogue (never run by this skill)

Each entry: command, effect, evidence impact, availability impact, reversibility, what it does not stop. Save the current state of the thing you are about to change first (the corresponding `get-*` or `describe-*` output).

**A1. Deactivate an access key.** `aws iam update-access-key --user-name example-user --access-key-id AKIAEXAMPLEEXAMPLE00 --status Inactive`. Effect: requests signed with the key are rejected. Evidence: ends live observation of the actor; the key and its history remain. Availability: breaks whatever legitimately uses the key. Reversible: yes, `--status Active`. Does not stop: temporary credentials already issued from the key's calls (check for `AssumeRole` or `GetSessionToken` events), other keys, console access.

**A2. Deny all permissions to a user.** `aws iam attach-user-policy --user-name example-user --policy-arn arn:aws:iam::aws:policy/AWSDenyAll`. Effect: an explicit deny overrides allows for that user. Evidence: none lost. Availability: the user and anything using its keys stop working. Reversible: `aws iam detach-user-policy` with the same arguments. Does not stop: actions by other principals the user created.

**A3. Revoke active role sessions.** `aws iam put-role-policy --role-name example-role --policy-name RevokeOlderSessions --policy-document file://revoke.json`, where `revoke.json` denies all actions on all resources with `"Condition": {"DateLessThan": {"aws:TokenIssueTime": "2026-12-08T12:00:00Z"}}` (use the time the lead chooses). Effect: every session issued earlier than that time for the role is denied; new sessions work. Evidence: none lost. Availability: all current users of the role must re-authenticate; the IAM documentation warns of lost unsaved work. Reversible: delete the inline policy (`aws iam delete-role-policy`). Does not stop: a new session by an attacker who can still assume the role; remove or narrow the trust policy as a separate decision. Cannot be applied to service-linked roles, and roles created by IAM Identity Center permission sets are revoked from Identity Center.

**A4. Remove a console password.** `aws iam delete-login-profile --user-name example-user`. Effect: the user cannot sign in to the console. Reversible: no; a new password must be created. Prefer A2 when reversibility matters.

**A5. Block public access on a bucket.** `aws s3api put-public-access-block --bucket example-bucket --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true --expected-bucket-owner 111122223333`. Effect: public ACLs and policies stop granting access. Evidence: save `get-bucket-policy` and `get-bucket-acl` output first; the settings do not delete the policy. Availability: breaks any intended public site. Reversible: yes, set the previous configuration.

**A6. Snapshot the volumes.** `aws ec2 create-snapshot --volume-id vol-0123456789abcdef0 --description "incident evidence"`. Effect: creates a snapshot (storage cost). Evidence: preserves disk state, not memory. Availability: none. Reversible: delete the snapshot (do not, until released).

**A7. Isolate an instance.** Replace its security groups with one that has no ingress and no egress rules: `aws ec2 modify-instance-attribute --instance-id i-0123456789abcdef0 --groups sg-0123456789abcdef0` (the isolation group must exist; a newly created group has a default allow-all egress rule that must be revoked first with `aws ec2 revoke-security-group-egress`). Effect: new traffic is cut; previously tracked connections may continue until they end. Evidence: keeps memory and disk. Availability: the instance's service stops. Reversible: set the original groups back (record them first with `describe-instances`).

**A8. Detach the instance profile.** `aws ec2 disassociate-iam-instance-profile --association-id iip-assoc-0123456789abcdef0`. Effect: no new role credentials from the instance. Does not stop: credentials already issued; pair with A3. Reversible: associate the profile again.

**A9. Stop the instance.** `aws ec2 stop-instances --instance-ids i-0123456789abcdef0`. Effect: stops compute. Evidence: loses memory and instance-store data; do only after the human decides. Reversible: start again; the lost evidence is not recoverable.

**A10. Revoke one security group rule.** `aws ec2 revoke-security-group-ingress --group-id sg-0123456789abcdef0 --security-group-rule-ids sgr-0123456789abcdef0`. Effect: removes that rule. Save the rule first with `describe-security-group-rules`. Reversible: authorise the same rule again.
