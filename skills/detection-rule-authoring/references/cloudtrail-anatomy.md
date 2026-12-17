# CloudTrail event anatomy

Checked against the CloudTrail User Guide pages "CloudTrail record contents", "CloudTrail userIdentity element" and "AWS Management Console sign-in events", and the CloudWatch Logs page "Supported logs and discovered fields", at the time of writing. Field availability varies by event and service; confirm against a real event.

## Event categories

- **Management events** (control plane): creating, changing and deleting resources, IAM changes, sign-in events. Recorded by default in trails and event data stores. `eventCategory` is `Management`.
- **Data events** (data plane): for example S3 object-level calls (`GetObject`, `PutObject`, `DeleteObject`) and Lambda `Invoke`. High volume, off by default, selected per trail. `eventCategory` is `Data`.
- Network activity events and Insights events are separate categories.
- Event history in the console and `cloudtrail lookup-events` covers management events for the last 90 days, one region at a time. A rule running over a trail's destination needs the trail to be multi-region, to include global service events as required, and to include data events if the behaviour is data-plane.

## Top-level fields used in rules

| Field | Notes |
|---|---|
| `eventTime` | UTC time the request was completed; the timestamp comes from the host serving the endpoint. |
| `eventSource` | Service endpoint, typically the short service name plus `.amazonaws.com` (`ec2.amazonaws.com`, `cloudtrail.amazonaws.com`, `signin.amazonaws.com`, `iam.amazonaws.com`). |
| `eventName` | The API action called. |
| `awsRegion` | Region the request was made to. |
| `sourceIPAddress` | Caller IP. For calls from AWS services it can be a service name instead of an IP; do not assume an address. |
| `userAgent` | Caller-supplied; truncated at 1 KB; attacker-controllable. |
| `userIdentity` | Who made the request (below). |
| `requestParameters` | Parameters sent with the request; shape depends on the API; may be absent or null; capped at 100 KB. |
| `responseElements` | Present for actions that make changes; null for read-only calls; shape depends on the API. For `ConsoleLogin` it holds the result. |
| `additionalEventData` | Extra data not in the request or response; capped at 28 KB. For `ConsoleLogin` it holds `MFAUsed`. |
| `errorCode`, `errorMessage` | Present when the request failed. A missing `errorCode` means the call did not return an error. Includes authorization failures. |
| `readOnly` | Whether the operation was read-only. |
| `eventType` | For example `AwsApiCall`, `AwsConsoleSignIn`, `AwsServiceEvent`. |
| `eventCategory`, `managementEvent` | Management versus data. |
| `eventID` | Unique GUID; use as the primary key for one event. |
| `recipientAccountId` | Account that received the event; can differ from `userIdentity.accountId` for cross-account access. |
| `tlsDetails`, `vpcEndpointId`, `sessionCredentialFromConsole` | Present only for some events or versions. |

## `userIdentity`

- `type`: how the identity authenticated. Documented values include `Root`, `IAMUser`, `AssumedRole`, `FederatedUser`, `AWSAccount`, `AWSService`, `Directory`, `Unknown`, `SAMLUser`, `WebIdentityUser`, `IdentityCenterUser`.
- `arn`, `principalId`, `accountId`, `userName`, `accessKeyId`: identity details. For roles, `arn` is the assumed-role session ARN and `userName` is the session name.
- `sessionContext.sessionIssuer`: for temporary credentials, the role or user that issued the session (`type`, `arn`, `userName`). Use `sessionContext.sessionIssuer.arn` to allow-list a role across all its sessions, rather than matching session names.
- `sessionContext.attributes.mfaAuthenticated` (string `"true"`/`"false"`) and `creationDate`: whether MFA was used to obtain the session, and when it was created.
- `invokedBy`: the AWS service that made the call on the caller's behalf, when applicable.

## Console sign-in event

`eventSource` is `signin.amazonaws.com`, `eventName` is `ConsoleLogin`, `eventType` is `AwsConsoleSignIn`. `responseElements.ConsoleLogin` is `Success` or a failure value. `additionalEventData.MFAUsed` is a string such as `Yes` or `No`. For root sign-ins the event is recorded in `us-east-1`, `us-east-2` or `us-west-2`; for IAM users the recorded region depends on the endpoint and whether an account alias cookie is present, so collect these events from every region the trail covers.

## Sigma and Logs Insights field paths

- Sigma on CloudTrail uses the record field names directly as field names (`eventName`, `eventSource`, `userIdentity.type`, `requestParameters.PublicAccessBlockConfiguration.BlockPublicAcls`), with `product: aws` and `service: cloudtrail` in `logsource`. The backend or pipeline maps them to the target schema; confirm the mapping for the backend in use.
- CloudWatch Logs Insights discovers JSON fields automatically for CloudTrail logs in a Standard-class log group. Nested objects use dot notation (`userIdentity.type`); arrays are addressed with a numeric position (`requestParameters.instancesSet.items.0.instanceId`). Dot notation does not traverse a field whose value is a JSON-encoded string.
- If the logs are in another store, the field paths may be flattened or renamed; ask for a sample.
