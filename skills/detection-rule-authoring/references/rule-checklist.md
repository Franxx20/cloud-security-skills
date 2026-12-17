# Rule quality checklist

Walk every item and report `pass`, `fail` or `n/a` with a reason for `fail` and `n/a`. A `fail` on items 1 to 6 is `should-fix` or `blocker` depending on whether the rule would miss the behaviour or flood the analysts.

1. **Specific selection.** The rule selects on `eventSource` and `eventName` (or an equivalent specific key) plus at least one narrowing condition where the event is common. A single common event name with no narrowing is a `fail`.
2. **No unbounded wildcards.** No leading or double wildcards on high-cardinality fields, no `*` standing in for a list that can be written out. Use `startswith`, `endswith` or an explicit list.
3. **Stable fields.** The rule uses fields that exist for every variant of the event and are not caller-controlled where trust is implied. `userAgent`, tags and session names are caller-controlled; matching on them to exclude activity is a `fail` unless justified.
4. **Outcome handled deliberately.** The rule says whether it covers success, failure or both (`errorCode` absent or present), and why.
5. **Tested.** There are positive and negative test events, and the rule was run against them, or the report states that it was not run.
6. **Real-event confirmed.** The event name and the field paths were checked against official documentation or a real sample event; anything unconfirmed is listed.
7. **False positives documented.** Benign sources are named with their tuning key (role ARN, automation account, change window), not broad wildcards.
8. **Allow-lists are narrow.** Exceptions are keyed by principal or role ARN (for example `userIdentity.sessionContext.sessionIssuer.arn`), in a separate selection, with an owner and a review date. No exclusion by region, service or user agent alone.
9. **Level justified.** `level` follows the likelihood of real compromise given the expected false positive rate, and is one of `informational`, `low`, `medium`, `high`, `critical`.
10. **Mapping honest.** The ATT&CK tactic and technique are verified in the current release, or the rule says "mapping not confirmed".
11. **Metadata complete.** `title`, `id` (UUID version 4), `status`, `description`, `references`, `author`, `date`, `tags`, `logsource`, `fields`, `falsepositives`, `level` are present. Ownership is recorded (`author` plus a custom field such as `owner` if the backend allows arbitrary fields, which the Sigma specification permits), and `status` is one of `stable`, `test`, `experimental`, `deprecated`, `unsupported`. New rules start as `experimental` or `test`.
12. **Log source stated.** The rule names where the event is recorded (management or data events, regions, trail type), and what is required for the log to exist.
13. **Blind spots listed.** Evasion paths and missing logging are written down.
14. **Cost and performance noted.** For a query rule, the scan scope and a reasonable window are stated; for a threshold rule, the grouping key and window.
15. **Response note present.** One paragraph says what to check first and who owns the rule.
16. **No secrets or real identifiers.** The rule and tests use placeholders.
