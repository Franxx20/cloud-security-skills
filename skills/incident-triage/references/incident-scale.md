# Incident severity scale

This scale rates a whole incident. It is separate from the finding vocabulary in `severity.md` (`blocker`, `should-fix`, `nit`, `info`), which rates one weakness in one reviewed artefact. Use the finding words for individual observations inside an incident (for example "bucket policy allows public read: `blocker`") and SEV levels for the incident as a whole. Never mix them in one field and never write "SEV-blocker".

The scale below is a default. If the organisation has its own incident scale, use that scale and say so; do not translate silently.

| Level | Criteria (any one is enough) | Typical response posture |
|---|---|---|
| SEV1 | Confirmed unauthorised access to production data or systems that is ongoing or unbounded; confirmed exfiltration of sensitive or regulated data; loss of control of an account (root or an administrator principal compromised); active destructive activity. | Immediate escalation to the incident lead and executive on-call; continuous work until contained. |
| SEV2 | Confirmed unauthorised access or credential compromise with limited or unknown scope; sensitive data exposed to the internet with evidence of access; compromised workload with a privileged role; security logging disabled by an unknown actor. | Same-day escalation; dedicated responder; scope work starts at once. |
| SEV3 | Suspected compromise or exposure without confirmation; exposure with no evidence of access; a leaked credential for a low-privilege or sandbox principal; policy or configuration drift that creates exposure and is already closed. | Investigate within the working day; escalate if facts upgrade it. |
| SEV4 | Detection with a likely benign explanation, a contained duplicate, a test, or a finding on a non-production resource with no data. | Record, confirm the benign explanation with evidence, close or hand to the owning team. |

## How to apply it

1. Rate on confirmed facts first. Then state the level that would apply if the leading hypothesis is true. A level can move up when facts arrive; write what fact would move it.
2. Considerations that raise a level: privileged principal involved, production account, data classification, evidence of access (not just exposure), activity still ongoing, logging gaps that prevent bounding the scope, multiple accounts.
3. Considerations that lower a level: access clearly confined to a sandbox, a documented and approved test, a short exposure window with logs showing no access.
4. When evidence cannot bound the scope, do not default low. Say "scope unbounded because <gap>" and rate on the assumption that the unobserved activity is possible.
5. Re-rate at every hand-off and say why the level changed.

## Difference from finding severity

| | Finding severity | Incident severity |
|---|---|---|
| Rates | One weakness in one artefact | A whole event under investigation |
| Words | `blocker`, `should-fix`, `nit`, `info` | SEV1 to SEV4 |
| Question answered | Should this change proceed? | Who needs to be engaged and how fast? |
| Changes with | A fix to that artefact | New facts about scope, access and impact |
