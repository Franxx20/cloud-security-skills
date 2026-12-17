# Severity vocabulary

Use exactly these four words in findings. Do not invent others (no "critical", "high", "medium", "low").

| Severity | Meaning | Expected action |
|---|---|---|
| `blocker` | A weakness that is exploitable or exposed now, or an action or state that would cause data loss, data exposure, privilege escalation or outage. For an investigation, it also covers a finding that makes the requested conclusion unsafe to act on. | Resolve before the change proceeds or immediately escalate to the human who owns the resource. |
| `should-fix` | A real weakness or risk that needs a precondition, has a limited blast radius, or is mitigated only by a control that could fail. | Fix soon; record an owner and a ticket. May ship with explicit acceptance. |
| `nit` | Minor hardening, clarity or consistency improvement that does not materially change risk. | Optional. If more than ten, summarise the pattern instead of listing each. |
| `info` | An observation with no required action: context, a limitation, a positive finding, or something checked and found fine. | None. |

Rules:
- Assign severity from observed evidence, not from the resource's name or a tag.
- State the precondition for exploitation when it is not "none".
- When evidence is incomplete, say which severity applies if the unverified fact turns out true, and mark the finding as unconfirmed.
