# Drift classification guide

For each drifted resource pick the class that the evidence supports. If two fit, say so and mark "unclassified". Signals are leads, not proof.

| Class | Signals | Typical recommendation |
|---|---|---|
| Out-of-band manual change | The attribute differs from the HCL and from state; a CloudTrail event from a console or CLI session lines up in time; change touches a rule, setting or policy people edit by hand during incidents | Codify in HCL if it should stay; revert by apply if not. Rate security relevance first |
| Another automation | The changing principal is a pipeline, controller or scheduled job role; other stacks tag or modify the same resource; two Terraform roots manage one object | Decide a single owner; remove the second manager; avoid `ignore_changes` as the only fix |
| Service-side mutation | Tags or attributes appear that no principal set (service-added tags, defaults filled after creation, rotated or generated values); no matching management event from a human | Codify the default, or accept with `ignore_changes` for that one attribute, with the risk stated |
| Deleted outside Terraform | Plan shows the object gone and the describe call returns not found for the right account and region | Recreate by apply, or remove from configuration, or import a replacement; check dependants |
| Config changed, not applied | State and account agree with each other but differ from the new HCL; this appears in `resource_changes`, not `resource_drift` | Normal apply flow; not drift |
| Provider or version behaviour | The diff appears after a provider upgrade with no account change; attribute shape or normalisation differs (ordering, case, defaults); lock file changed | Pin or upgrade deliberately; read the provider changelog; do not treat as an account change |
| Refresh failure, not drift | Access denied, throttling or wrong account or region messages; many resources "gone" at once | Fix access, re-run; do not act on the deletions |
| Unclassified | Evidence does not separate the classes | State what would settle it |

## Security relevance of attributes

Treat as security-relevant, and rate before anything else: IAM policy documents and trust policies, attached policies and permissions boundaries, security group and network ACL rules, public access block and bucket policies, encryption settings and key policies, logging and trail configuration (enabled, destination, log validation), secret and parameter resources, load balancer listeners and certificates.

A manual widening of an inbound rule, a new principal in a trust policy or a stopped trail is a possible compromise or an unsafe emergency fix. Report it as such and point to `incident-triage` when the change is not explained.

## Choosing the recommendation

- **Codify in HCL:** the live value is intended. The change goes through normal review.
- **Revert by apply:** the live value is unintended. Capture the before and after first; apply is run by the human or CI.
- **Import:** an unmanaged resource should come under management. The human writes the HCL and runs the import.
- **Accept with `ignore_changes`:** only for attributes owned by another system. It hides all later changes to that attribute, including unwanted ones; record an owner and a review date.
