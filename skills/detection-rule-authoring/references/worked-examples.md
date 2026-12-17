# Worked examples

Three complete rules. Sigma structure, field names, `status` and `level` values and the `|startswith` style modifiers follow the Sigma rules specification and modifiers appendix (version 2.1.0, release date 2025-08-02) and the CloudTrail logsource convention (`product: aws`, `service: cloudtrail`) used by rules in the SigmaHQ repository. ATT&CK IDs were checked on attack.mitre.org (ATT&CK v20.1 was current when checked). The tactic tags `defense-impairment` and `stealth` appear in current SigmaHQ rules, but the published Sigma tags appendix (2.1.0) predates them and lists `defense-evasion`; confirm which your converter accepts.

Test events are constructed from the documented record fields, with placeholders. They show intent and syntax. Compare each against a real event from the account before relying on `requestParameters` or `responseElements` shapes. None of this was run against a backend or account.

## Contents

1. CloudTrail logging stopped or trail deleted
2. Console login without MFA
3. Security group opened to the internet

---

## 1. CloudTrail logging stopped or trail deleted

Behaviour: someone stops logging on a trail or deletes it. Threat: an actor removes the record of what follows. Mapping: Defense Impairment, `T1685.002` Disable or Modify Tools: Disable or Modify Cloud Log (formerly `T1562.008`; the old URL redirects).

```yaml
title: CloudTrail Trail Logging Stopped or Trail Deleted
id: d2130009-0713-4032-a5ef-3474bf3840f9
status: experimental
description: |
    Detects a StopLogging or DeleteTrail call against CloudTrail. Stopping or
    deleting a trail removes the audit record for later activity.
references:
    - https://attack.mitre.org/techniques/T1685/002/
    - https://docs.aws.amazon.com/awscloudtrail/latest/userguide/best-practices-security.html
author: example-team
date: 2026-12-17
tags:
    - attack.defense-impairment
    - attack.t1685.002
logsource:
    product: aws
    service: cloudtrail
detection:
    selection:
        eventSource: cloudtrail.amazonaws.com
        eventName:
            - StopLogging
            - DeleteTrail
    filter_approved_automation:
        userIdentity.sessionContext.sessionIssuer.arn: arn:aws:iam::111122223333:role/example-trail-maintenance
    condition: selection and not filter_approved_automation
fields:
    - eventTime
    - eventName
    - errorCode
    - userIdentity.arn
    - sourceIPAddress
    - requestParameters.name
falsepositives:
    - Planned trail replacement or migration by the logging team, run through the maintenance role
level: high
```

CloudWatch Logs Insights (logs delivered to a log group in the same account):

```
fields @timestamp, eventName, errorCode, userIdentity.arn, sourceIPAddress, requestParameters.name
| filter eventSource = "cloudtrail.amazonaws.com" and eventName in ["StopLogging", "DeleteTrail"]
| filter isempty(userIdentity.sessionContext.sessionIssuer.arn) = 1 or userIdentity.sessionContext.sessionIssuer.arn != "arn:aws:iam::111122223333:role/example-trail-maintenance"
| sort @timestamp desc
| limit 50
```

The second `filter` keeps events with no session issuer (for example root or IAM user calls) explicitly, because comparing a missing field with `!=` may not behave as expected; `isempty()` returns 1 for a missing or empty field. Test with negative test 3.

Positive test 1 (must match): an IAM user stops a trail.

```json
{"eventVersion":"1.08","userIdentity":{"type":"IAMUser","arn":"arn:aws:iam::111122223333:user/example-user","accountId":"111122223333","userName":"example-user"},"eventTime":"2026-12-17T10:15:00Z","eventSource":"cloudtrail.amazonaws.com","eventName":"StopLogging","awsRegion":"us-east-1","sourceIPAddress":"203.0.113.10","userAgent":"aws-cli/2.0","requestParameters":{"name":"example-trail"},"responseElements":null,"eventType":"AwsApiCall","recipientAccountId":"111122223333"}
```

Positive test 2 (must match): the same call denied (`errorCode` set). The rule keeps failed attempts on purpose: an attempt is itself a signal.

```json
{"userIdentity":{"type":"IAMUser","arn":"arn:aws:iam::111122223333:user/example-user"},"eventSource":"cloudtrail.amazonaws.com","eventName":"DeleteTrail","errorCode":"AccessDenied","requestParameters":{"name":"example-trail"},"sourceIPAddress":"203.0.113.10"}
```

Negative test 1 (must not match): `StartLogging` on the same trail (different event name).

Negative test 2 (must not match): `StopLogging` made by the approved maintenance role: `userIdentity.sessionContext.sessionIssuer.arn` is `arn:aws:iam::111122223333:role/example-trail-maintenance`.

Negative test 3 (check the filter): a root-user `StopLogging` has no `sessionContext`; it must still match. If it does not, the filter handles missing fields wrongly for the backend.

False positives and tuning: planned trail migration (allow-list the maintenance role ARN, with an owner and review date). Do not allow-list by region or user agent.

Blind spots: `UpdateTrail` (turning off multi-region or global events), `PutEventSelectors` (removing data or management selectors), `PutInsightSelectors`, `StopEventDataStoreIngestion` for CloudTrail Lake, removing the destination bucket's permissions, deleting or altering the log group the trail delivers to, and any activity in a region or account with no trail. If logging is stopped, later events are missing, so pair the rule with a check of trail status (`IsLogging`) from a second source. A deleted trail's earlier events may remain only in the 90-day event history.

Level: `high`, because the event is rare in a stable account and its meaning is serious. Response note: confirm the principal and source IP; read the trail's current state with `aws cloudtrail get-trail-status`; look up what that principal did before and after in event history; treat as an incident if the actor is unexpected. Owner: logging team.

---

## 2. Console login without MFA

Behaviour: a successful console sign-in by an IAM user or root without MFA. Threat: use of a stolen or weak password. Mapping: `T1078.004` Valid Accounts: Cloud Accounts (tactics listed on ATT&CK: Stealth, Persistence, Privilege Escalation, Initial Access).

```yaml
title: Successful Console Login Without MFA by IAM User or Root
id: 2d1365b7-53b5-481b-b6d6-a4690c6952d0
status: experimental
description: |
    Detects a successful AWS console sign-in by an IAM user or the root user where
    the sign-in event records that MFA was not used.
references:
    - https://attack.mitre.org/techniques/T1078/004/
    - https://docs.aws.amazon.com/awscloudtrail/latest/userguide/cloudtrail-event-reference-aws-console-sign-in-events.html
author: example-team
date: 2026-12-17
tags:
    - attack.initial-access
    - attack.persistence
    - attack.privilege-escalation
    - attack.stealth
    - attack.t1078.004
logsource:
    product: aws
    service: cloudtrail
detection:
    selection:
        eventSource: signin.amazonaws.com
        eventName: ConsoleLogin
        responseElements.ConsoleLogin: Success
        additionalEventData.MFAUsed: 'No'
        userIdentity.type:
            - IAMUser
            - Root
    filter_break_glass:
        userIdentity.arn: arn:aws:iam::111122223333:user/example-break-glass
    condition: selection and not filter_break_glass
fields:
    - eventTime
    - userIdentity.type
    - userIdentity.arn
    - sourceIPAddress
    - userAgent
    - awsRegion
falsepositives:
    - Documented break-glass users, if the organisation allows sign-in without MFA for them
    - Accounts not yet enrolled in MFA during a rollout
level: medium
```

Logs Insights:

```
fields @timestamp, userIdentity.type, userIdentity.arn, sourceIPAddress, awsRegion
| filter eventSource = "signin.amazonaws.com" and eventName = "ConsoleLogin"
| filter responseElements.ConsoleLogin = "Success" and additionalEventData.MFAUsed = "No"
| filter userIdentity.type in ["IAMUser", "Root"]
| sort @timestamp desc
| limit 50
```

Sigma matches strings case-insensitively by default; Logs Insights comparison is case-sensitive, so confirm the casing of `MFAUsed` values (`Yes`, `No`) in real events.

Positive test (must match): based on the documented sign-in record.

```json
{"eventVersion":"1.08","userIdentity":{"type":"IAMUser","arn":"arn:aws:iam::111122223333:user/example-user","accountId":"111122223333","userName":"example-user"},"eventTime":"2026-12-17T09:00:00Z","eventSource":"signin.amazonaws.com","eventName":"ConsoleLogin","awsRegion":"us-east-1","sourceIPAddress":"203.0.113.20","requestParameters":null,"responseElements":{"ConsoleLogin":"Success"},"additionalEventData":{"MobileVersion":"No","MFAUsed":"No"},"eventType":"AwsConsoleSignIn","recipientAccountId":"111122223333"}
```

Negative tests (must not match): (1) the same event with `"MFAUsed":"Yes"`; (2) the same event with `"responseElements":{"ConsoleLogin":"Failure"}`; (3) a federated or role sign-in where `userIdentity.type` is `AssumedRole` or `SAMLUser`, with `MFAUsed` `No`; (4) the same user via the break-glass allow-list.

False positives and tuning: break-glass users (allow-list by ARN, with an owner); MFA rollout (time-boxed, tracked). Federated sign-ins record MFA at the identity provider, not in AWS; this rule does not cover them, so check the provider's own logs.

Blind spots: programmatic access (access keys do not produce console sign-ins, so a key used without MFA is not seen); sessions started with a federation sign-in token; sign-in regions differ by user type and endpoint (root sign-ins are recorded in `us-east-1`, `us-east-2` or `us-west-2`), so the trail must collect from all of them; an account where MFA is not enforced makes this rule noisy rather than precise.

Level: `medium`. Rise to `high` for the root user. Response note: confirm with the user out of band; check source IP, user agent and the principal's actions in the following hour; check whether MFA is registered (`aws iam list-mfa-devices --user-name example-user`). Owner: identity team.

---

## 3. Security group opened to the internet

Behaviour: an ingress rule is added to a security group with source `0.0.0.0/0` or `::/0` on a sensitive port. Threat: new internet exposure of a service. Mapping: not confirmed. Candidates verified to exist: `T1686.001` Disable or Modify System Firewall: Cloud Firewall (Defense Impairment; fits when the aim is to weaken controls) and `T1190` Exploit Public-Facing Application (a later step, not the rule change). Prefer to omit the technique tag rather than assert a weak fit; this example tags the tactic only.

Because `ipPermissions` is an array, which part of the request carries the CIDR depends on the call. The Sigma field below selects the first CIDR range; a backend may or may not match any array item, so verify with a request that adds several ranges.

```yaml
title: Security Group Ingress Rule Added for Any IPv4 Address
id: f2eb52a9-ce38-44da-b1e0-229ad22f0b19
status: experimental
description: |
    Detects AuthorizeSecurityGroupIngress where a requested IPv4 range is 0.0.0.0/0.
    A companion rule or a second selection is needed for IPv6 (::/0); see blind spots.
references:
    - https://docs.aws.amazon.com/vpc/latest/userguide/security-group-rules.html
author: example-team
date: 2026-12-17
tags:
    - attack.defense-impairment
logsource:
    product: aws
    service: cloudtrail
detection:
    selection:
        eventSource: ec2.amazonaws.com
        eventName: AuthorizeSecurityGroupIngress
        requestParameters.ipPermissions.items.ipRanges.items.cidrIp: 0.0.0.0/0
    filter_failed:
        errorCode|exists: true
    filter_approved_pipeline:
        userIdentity.sessionContext.sessionIssuer.arn: arn:aws:iam::111122223333:role/example-edge-network-deployer
    condition: selection and not filter_failed and not filter_approved_pipeline
fields:
    - eventTime
    - userIdentity.arn
    - sourceIPAddress
    - userAgent
    - requestParameters.groupId
falsepositives:
    - Public web tier security groups meant to accept 80 and 443 from anywhere, applied by the approved deployment role
level: medium
```

The exact path `requestParameters.ipPermissions.items.ipRanges.items.cidrIp` follows how security tooling vendors flatten this event; it is not confirmed against a raw event here. IPv6 ranges use `cidrIpv6` in the API model (`Ipv6Ranges`, `CidrIpv6`); the equivalent path under `ipv6Ranges` is not confirmed.

Logs Insights (first item only, plus a raw-text fallback for other items):

```
fields @timestamp, userIdentity.arn, sourceIPAddress, requestParameters.groupId
| filter eventSource = "ec2.amazonaws.com" and eventName = "AuthorizeSecurityGroupIngress"
| filter isempty(errorCode) = 1
| filter requestParameters.ipPermissions.items.0.ipRanges.items.0.cidrIp = "0.0.0.0/0"
   or @message like /"cidrIp":\s*"0\.0\.0\.0\/0"/
   or @message like /"cidrIpv6":\s*"::\/0"/
| sort @timestamp desc
| limit 50
```

`isempty(errorCode) = 1` keeps events where no error was recorded. The raw-text clauses are a safety net for array items beyond the first and for IPv6; they depend on the stored JSON formatting and must be tested.

Positive test 1 (must match): an IPv4 any-address rule on port 22.

```json
{"eventVersion":"1.08","userIdentity":{"type":"IAMUser","arn":"arn:aws:iam::111122223333:user/example-user"},"eventTime":"2026-12-17T11:00:00Z","eventSource":"ec2.amazonaws.com","eventName":"AuthorizeSecurityGroupIngress","awsRegion":"us-east-1","sourceIPAddress":"203.0.113.30","requestParameters":{"groupId":"sg-0123456789abcdef0","ipPermissions":{"items":[{"ipProtocol":"tcp","fromPort":22,"toPort":22,"ipRanges":{"items":[{"cidrIp":"0.0.0.0/0"}]}}]}},"responseElements":{"_return":true},"eventType":"AwsApiCall","recipientAccountId":"111122223333"}
```

Positive test 2 (must match with the Logs Insights fallback; shows the array limit): two ranges where the any-address range is second.

```json
{"eventSource":"ec2.amazonaws.com","eventName":"AuthorizeSecurityGroupIngress","requestParameters":{"groupId":"sg-0123456789abcdef0","ipPermissions":{"items":[{"ipProtocol":"tcp","fromPort":443,"toPort":443,"ipRanges":{"items":[{"cidrIp":"198.51.100.0/24"},{"cidrIp":"0.0.0.0/0"}]}}]}}}
```

Negative tests (must not match): (1) the same call with `"cidrIp":"198.51.100.0/24"` only; (2) `RevokeSecurityGroupIngress` with `0.0.0.0/0` (removal, different event name); (3) a denied call (`"errorCode":"Client.UnauthorizedOperation"`) with `0.0.0.0/0`; (4) the approved deployment role with `0.0.0.0/0` on port 443.

False positives and tuning: public web tiers (allow-list the deployer role ARN, and consider a second rule restricted to administrative and database ports using `fromPort` and `toPort`). Do not allow-list by group name or tag alone: both are caller-controlled.

Blind spots: `ModifySecurityGroupRules` (changes existing rules, a different event name), rules created through other paths that record the CIDR in a different shape (the shorthand CLI flags may be recorded differently from `--ip-permissions`; capture both from real events), IPv6 `::/0` (needs the second selection), prefix lists that contain `0.0.0.0/0`, referencing another already-open group, network ACL changes, route table changes that expose a private subnet, and changes made in a region without a trail.

Level: `medium`; consider `high` when restricted to administrative or database ports with an any-address source. Response note: look up the group's current rules with `aws ec2 describe-security-group-rules --filters Name=group-id,Values=GROUP_ID`, check which interfaces use the group, and decide with the owner whether the exposure is intended. Owner: platform or network team.
