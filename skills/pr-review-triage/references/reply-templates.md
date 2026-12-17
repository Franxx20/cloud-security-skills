# Reply templates

Replies are short, factual and specific. They are shown verbatim in the menu and posted verbatim after approval. Replace every `<...>`. Do not paste secrets, tokens or internal hostnames. Do not argue with the reviewer; state what was done or why not.

## Apply

```
Fixed in <short sha>: <what changed in one sentence>. <Test or check that covers it, if any.>
```

Examples:
- "Fixed in a1b2c3d: the handler now checks the record owner before returning it. Added `test_report_other_user_denied`."
- "Fixed in a1b2c3d: renamed `tmp` to `retry_budget` and removed the unused import."

Rules: the commit id must be on the PR branch on the remote before this is posted. If only part of the comment was addressed, say which part.

## Decline

```
Not changing this: <one-sentence technical reason>. <Residual risk, if the comment is security-relevant: ...> Happy to revisit if <condition>.
```

Examples:
- "Not changing this: the value comes from our own constant `DEFAULT_TIMEOUT`, never from request data, so there is no injection path. Residual risk: none identified; if this ever takes user input the check must be added."
- "Not changing this: the suggested alias changes the public function signature, which other packages import. Tracking the rename separately would avoid a breaking change here."

Rules: a decline needs a reason a reviewer can check in the code. "Out of scope" is a defer, not a decline. A security-relevant decline always states the residual risk, even if it is "none identified because ...". Never decline by weakening a test or a security control.

## Defer

```
Agreed this should be done, but it is outside this PR's scope: <why>. Tracking it as "<proposed follow-up title>" <link, once the human has filed it>.
```

Rules: do not create the follow-up issue unless the human asked; until a link exists, say "to be filed" and list the title in the result report.

## Duplicate and already fixed

- Duplicate: "Covered by the thread at <URL>; replying there."
- Already fixed: "Already addressed in <short sha> (<path>:<line>): <one sentence>."

## Question

```
<Direct answer in one or two sentences, with the path:line it rests on.> No code change planned unless you see a gap.
```

A question that only the human can answer is shown in the menu without a reply and left unposted until the human supplies the answer.
