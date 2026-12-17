# Verified commands

Checked against `gh` 2.105.0 help output and, for the read queries, run against a public repository. The two mutations were verified against the live GraphQL schema (input names and types) but not executed; run them once on a single thread and read the result before doing the rest.

`OWNER`, `REPO`, `N` are placeholders. Run from a clone of the repository, or add `-R OWNER/REPO` to `gh pr` commands.

## 1. Find the pull request by head branch (read)

```
git branch --show-current
git status --short
gh pr list --head "BRANCH" --state open --json number,url,headRefName,headRefOid,isCrossRepository,headRepositoryOwner
```

`--head` takes the branch name only; the `owner:branch` form is not supported. For a fork PR check `isCrossRepository` and `headRepositoryOwner`. If more than one entry returns, ask the human which.

## 2. Plain comments and review summaries (read)

```
gh pr view N --json comments,reviews,headRefName,headRefOid
```

`comments` are plain conversation comments (fields include `author`, `body`, `url`, `createdAt`). `reviews` are review submissions (fields include `author`, `body`, `state`, `submittedAt`); a review body can hold feedback of its own. Review line comments are not in this output; use section 3.

## 3. Review threads with resolved state (read)

The REST endpoint `GET /repos/OWNER/REPO/pulls/N/comments` lists review comments but exposes no thread resolution. GraphQL `PullRequest.reviewThreads` does. Save this as `threads.graphql`:

```
query($owner: String!, $repo: String!, $number: Int!, $endCursor: String) {
  repository(owner: $owner, name: $repo) {
    pullRequest(number: $number) {
      headRefOid
      reviewThreads(first: 50, after: $endCursor) {
        pageInfo { hasNextPage endCursor }
        nodes {
          id
          isResolved
          isOutdated
          path
          line
          originalLine
          viewerCanReply
          viewerCanResolve
          resolvedBy { login }
          comments(first: 50) {
            totalCount
            nodes { id fullDatabaseId url body createdAt author { __typename login } authorAssociation }
          }
        }
      }
    }
  }
}
```

```
gh api graphql --paginate --slurp -F owner=OWNER -F repo=REPO -F number=N -F query=@threads.graphql
```

- `--paginate` needs the `$endCursor` variable and the `pageInfo { hasNextPage endCursor }` selection, both present above. `--slurp` wraps all pages into one outer array. `--slurp` cannot be combined with `--jq`; pipe the output to `jq` instead.
- `line` is null for an outdated thread; use `originalLine` then.
- A thread with `comments.totalCount` above 50 needs a second query for its remaining comments; say so rather than guessing.
- Thread `id` (`PRRT_...`) is what the reply and resolve mutations take. `viewerCanReply` and `viewerCanResolve` tell you whether the current credentials may.
- Author kind: `author.__typename` is `Bot` for app accounts and `User` for people. When it is missing or unclear, treat the author as human.

## 4. Reply to a thread (write, after approval)

```
gh api graphql -F thread=THREAD_ID -F body=@reply.txt -f query='
mutation($thread: ID!, $body: String!) {
  addPullRequestReviewThreadReply(input: {pullRequestReviewThreadId: $thread, body: $body}) {
    comment { id url }
  }
}'
```

Write the approved reply text to `reply.txt` first so shell quoting cannot alter it. The result `comment.url` is the proof the reply exists; record it.

Alternative via REST: `POST /repos/OWNER/REPO/pulls/N/comments/COMMENT_ID/replies` with required string `body`; `COMMENT_ID` is the numeric `id` of a top-level review comment (replies to replies are not supported). Obtain it from `gh api repos/OWNER/REPO/pulls/N/comments`.

A plain conversation comment reply: `gh pr comment N --body-file reply.txt`. Do not use `--edit-last` or `--delete-last`.

## 5. Resolve a thread (write, after its reply succeeded and the menu said resolve)

```
gh api graphql -F thread=THREAD_ID -f query='
mutation($thread: ID!) {
  resolveReviewThread(input: {threadId: $thread}) { thread { isResolved } }
}'
```

Check `isResolved` is true in the result. `unresolveReviewThread` exists; use it only if the human asks.

## 6. Commit and push (only when the human said so)

```
git add <only the files changed for approved items>
git commit
git push
git rev-parse --short HEAD
```

Plain `git push` of the PR head branch only. Never `--force` or `--force-with-lease`; if the push is rejected, stop and report. Follow the repository's commit message convention. Keep the commit id for the replies. Do not stage unrelated files.

## What this skill never runs

`gh pr merge`, `gh pr review --approve`, `gh pr review --request-changes`, dismissal of any review, `gh pr close`, edits or deletions of other people's comments, any force push.
