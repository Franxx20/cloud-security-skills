# Policy evaluation logic (summary)

Checked against the IAM User Guide pages "Policy evaluation logic", "How AWS enforcement code logic evaluates requests to allow or deny access", "Cross-account policy evaluation logic" and "IAM JSON policy elements: Condition operators" at the time of writing. The service pages change; re-check an edge case before relying on it.

## Order of decision

1. Everything is denied by default (implicit deny), except the account root user.
2. **Explicit deny wins.** The enforcement code looks at every applicable policy (RCPs, SCPs, resource-based policies, identity-based policies, permissions boundaries, session policies). One matching `Deny` ends the evaluation as Deny.
3. **RCPs** (resource control policies) apply to resources in the account where they attach. If no RCP statement allows the action, the result is Deny. An AWS managed policy `RCPFullAWSAccess` is attached automatically when RCPs are enabled, so by default an Allow exists.
4. **SCPs** apply to principals in the account where they attach. If no SCP statement allows the action, the result is Deny.
5. **Resource-based policy** (same account): for most services an Allow for the principal in either the identity policy or the resource policy is enough. IAM role trust policies and KMS key policies are exceptions: they must explicitly allow the principal.
6. **Identity-based policies:** at least one statement must allow the action (unless step 5 already granted it directly, see below).
7. **Permissions boundary:** if the principal has one, it must also allow the action. The result is the intersection of identity policies and the boundary.
8. **Session policy:** for a role session or federated user session created with a session policy, that policy must also allow the action.

SCPs and RCPs never grant anything by themselves; they set the maximum. A boundary and a session policy also only limit.

## Same-account resource policies and who they name

How a resource-based policy interacts with boundaries and session policies depends on what it names:
- **An IAM user ARN** (not a federated user): the grant is not limited by an implicit deny in the identity policy or the boundary.
- **A role ARN**: the grant is limited by an implicit deny in a boundary or session policy, because the requester is the role session.
- **A role session ARN** (`arn:aws:sts::111122223333:assumed-role/example-role/session-name`) or a federated user session ARN: the grant goes directly to the session and is not limited by an implicit deny in identity policies, boundary or session policy.
- A wildcard `Principal` combined with `aws:PrincipalArn` does not get the direct-grant behaviour; boundaries and session policies still limit it unless the identity policies contain an explicit deny.

Review consequence: a bucket or key policy that names a user or a session ARN can allow access that the identity side and a boundary do not. Read resource policies as grants in their own right.

## Cross-account

Both sides must allow. The principal's identity-based policy must allow the action on the resource, and the resource-based policy in the other account must allow that principal (an account, user, role, session or service). A role trust policy is the resource-based policy for `sts:AssumeRole`. After assumption the caller acts as the role in the resource's account, under that role's identity policies. SCPs and RCPs of either organization can add denies.

## Conditions that decide outcomes

- If a condition key is absent from the request context, a positive operator (`StringEquals`, `ArnLike`) is false, and a negative operator (`StringNotEquals`, `StringNotLike`, `ArnNotLike`) is true. The exceptions are the `...IfExists` variants and `Null`.
- `...IfExists` evaluates true when the key is absent; when present it applies the operator.
- `Null: {"key": "true"}` is true when the key is absent. Use it to require or forbid a key explicitly.
- `ForAllValues` on a multi-valued key passes for an empty or missing key unless a `Null` check is added; prefer `ForAnyValue` for "at least one" checks.

## Elements that change meaning

- `NotAction` with `Allow` grants every action except those listed, bounded by `Resource`. With `Deny` it denies everything except the list.
- `NotResource` mirrors this for resources.
- `NotPrincipal` is supported only with `Effect: Deny`, in some resource policies, not in identity policies or trust policies. AWS recommends `aws:PrincipalArn` with `ArnNotEquals` instead, and warns that a `NotPrincipal` deny also denies any principal that has a permissions boundary.

## Confused-deputy keys

- Cross-account third party assuming a role: `sts:ExternalId` in the trust policy. The external ID must be unique per customer and chosen by the third party, not by you.
- A service principal acting on your resource (for example `cloudtrail.amazonaws.com` writing to a bucket): constrain the resource policy with `aws:SourceArn` (a specific resource), `aws:SourceAccount` (an account), `aws:SourceOrgID` or `aws:SourceOrgPaths` (an organization or path). A service principal with no such condition authorises that service acting for anyone.

## Condition keys used in this skill

Global: `aws:SourceArn`, `aws:SourceAccount`, `aws:SourceOrgID`, `aws:PrincipalOrgID`, `aws:PrincipalArn`, `aws:PrincipalIsAWSService`, `aws:MultiFactorAuthPresent`, `aws:MultiFactorAuthAge`, `aws:SourceIp`, `aws:SourceVpce`, `aws:SourceVpc`, `aws:RequestedRegion`, `aws:ViaAWSService`, `aws:TokenIssueTime`, `aws:ResourceOrgID`, `aws:PrincipalTag/tag-key`. Service keys: `sts:ExternalId`, `sts:SourceIdentity`, `sts:RoleSessionName`, `iam:PassedToService`, `iam:PermissionsBoundary`, `iam:AssociatedResourceArn`. Each name was found in the IAM global and IAM-service condition key references. The precise semantics of availability (for example `aws:MultiFactorAuthPresent` is documented as not present for federated identities or for requests signed with long-term access keys) are in those pages; check before building a Deny on a key.

## Estimating "is this Resource * required"

Open the service's entry in the Service Authorization Reference. Each action lists the resource types it supports. If the column is empty the action cannot be scoped to a resource and `Resource: "*"` is correct (many `List*` and `Describe*` actions). If a resource type is listed, an ARN pattern can be used. The same table has an access-level column; "Permissions management" marks actions that change who can do what.
