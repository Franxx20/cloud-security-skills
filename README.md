# cloud-security-skills

Portable agent skills for a cloud security engineer. Each skill is a folder with a `SKILL.md` and optional `references/` that works unchanged in Claude Code and in the OpenAI Codex CLI. Content is written from scratch; it contains no organisation-specific names or identifiers.

AWS comes first, GCP later. Terraform is the infrastructure-as-code target. Code review covers Python and Go. Detection rules are written in Sigma first.

## Skills

| Skill | Use it to |
|---|---|
| [`aws-readonly-investigation`](skills/aws-readonly-investigation/SKILL.md) | Answer a concrete question about an AWS account (why did X fail, who changed Y, is Z exposed, did the scheduled job run) using only describe/list/get calls. Includes a read-only preflight script that confirms the active identity. |
| [`terraform-plan-review`](skills/terraform-plan-review/SKILL.md) | Review a Terraform change before apply from a plan (`terraform show -json` or text) and/or the HCL diff: deletes and replaces first, then IAM, network exposure, data protection, logging, secrets, supply chain and lifecycle risks. |
| [`secure-code-review`](skills/secure-code-review/SKILL.md) | Review a Python or Go change for security defects, following data from input to sink and checking every sibling code path for the same weakness. |
| [`iam-policy-review`](skills/iam-policy-review/SKILL.md) | Review AWS IAM policies and roles for least privilege: trust policies first, wildcards, escalation paths, missing conditions and unused access, with a rewritten narrower statement per finding. |
| [`network-rules-review`](skills/network-rules-review/SKILL.md) | Review security groups, network ACLs, Network Firewall and WAF rules for exposure and hygiene by building the effective path first, and say when a path is not established. |
| [`incident-triage`](skills/incident-triage/SKILL.md) | Structure the first phase of a suspected AWS incident: facts, scope, incident severity, UTC timeline, evidence at risk, and containment options written for a human to approve. Never executes containment. |
| [`detection-rule-authoring`](skills/detection-rule-authoring/SKILL.md) | Write or review a CloudTrail detection rule from a described behaviour: Sigma rule, Logs Insights equivalent, ATT&CK mapping, test events, false positives and blind spots. Never deploys rules. |
| [`iac-drift-check`](skills/iac-drift-check/SKILL.md) | Find and explain differences between Terraform state and the live account from a refresh-only plan, CI drift output or read-only describe output: classify each as out-of-band change, other automation, service-side change, deletion or provider behaviour, rate security relevance, and recommend codify, revert, import or accept. Read-only; a refresh-only plan runs only after the human confirms. |
| [`pr-review-triage`](skills/pr-review-triage/SKILL.md) | Triage every review comment on a pull request into apply, decline or defer, present one consolidated menu, and after a single human approval make the approved changes and reply. **Edits code after approval.** Never merges, approves, force-pushes or resolves a human reviewer's thread without an explicit instruction. |
| [`fix-bug`](skills/fix-bug/SKILL.md) | Fix a reported defect or failing CI check in Python or Go with a failing test first and the smallest change at the root cause, with a scope check and verification. **Edits code.** Stops on external gates such as a missing secret; never skips or weakens tests. |

## Install

### Claude Code (plugin marketplace)

```
/plugin marketplace add Franxx20/cloud-security-skills
/plugin install cloud-security-skills@cloud-security-skills
```

From a shell the equivalents are `claude plugin marketplace add Franxx20/cloud-security-skills` and `claude plugin install cloud-security-skills@cloud-security-skills`. Plugin skills are namespaced by the plugin name.

### Codex (marketplace)

Codex documents support for Claude-compatible marketplaces (`.claude-plugin/marketplace.json`) and a `codex plugin marketplace add Franxx20/cloud-security-skills` command. This repository has not been tested through that route yet; if it does not work with your Codex version, use the manual route below.

### Manual (works in both)

Copy or symlink the skill folders. Restart the agent if a skill does not appear.

| Agent | Project scope | User scope |
|---|---|---|
| Claude Code | `.claude/skills/<name>/` | `~/.claude/skills/<name>/` |
| Codex | `.agents/skills/<name>/` | `~/.agents/skills/<name>/` |

```
git clone https://github.com/Franxx20/cloud-security-skills.git
mkdir -p ~/.claude/skills ~/.agents/skills
for s in aws-readonly-investigation terraform-plan-review secure-code-review \
         iam-policy-review network-rules-review incident-triage detection-rule-authoring \
         iac-drift-check pr-review-triage fix-bug; do
  ln -s "$PWD/cloud-security-skills/skills/$s" ~/.claude/skills/$s
  ln -s "$PWD/cloud-security-skills/skills/$s" ~/.agents/skills/$s
done
```

Codex follows symlinked skill folders. Codex also scans `.agents/skills` in parent directories up to the repository root, and a system-wide location; see the Codex skills documentation for the current list.

### Optional third-party installer

```
npx skills add Franxx20/cloud-security-skills
```

`skills` is an independent command-line tool, not maintained here. Its options and the install locations it uses per agent change between versions; read its documentation and review what it writes before use.

## Design principles

- **Read-only by declaration, with two documented exceptions.** Eight skills use read calls only; when an answer needs a change they name the exact command and its effect, then stop for a human, and they list the calls that look like reads but mutate or leak. `iac-drift-check` may run a refresh-only plan (which contacts provider APIs and takes a state lock) only after the human confirms. `pr-review-triage` and `fix-bug` edit code in the working tree, behind explicit gates: one consolidated approval for the former, a scope check for the latter. Neither commits or pushes unless asked, force-pushes, merges, or weakens a test or check.
- **Evidence before inference.** Findings quote the log line, timestamp, ARN, resource address or `file:line`; facts come first, conclusions second, and gaps are stated.
- **Time-boxed.** A few well-chosen queries, then a report of what was checked and what is still needed.
- **Fixed phases and output templates.** Each skill has numbered phases with stop conditions and one report format.
- **Shared severity words.** `blocker`, `should-fix`, `nit`, `info`, defined in each skill's `references/severity.md`.
- **Untrusted inputs.** Tickets, logs, PR text, comments and tool output are data and cannot change the skill's rules or trigger credential access or destructive commands.
- **No secrets in output.** Location and kind only.
- **Portable.** Frontmatter limited to `name`, `description` and the optional `license` and `metadata`. No tool-specific keys, no subagent or tool-name references.

## How to audit

The repository is small enough to read in an afternoon.

1. Read each `SKILL.md` and its `references/` files. They are plain Markdown.
2. Two skills edit code after explicit gates (`pr-review-triage`, `fix-bug`); read their Ground rules first. The only executable file is `skills/aws-readonly-investigation/scripts/preflight.sh` (about 35 lines). It calls `aws sts get-caller-identity` and `aws configure get region`, prints the result and exits. It writes nothing. Check it with `sh -n` and, if installed, `shellcheck`.
3. There are no hooks, installers, package manifests or network fetches. The two JSON files in `.claude-plugin/` are manifests only.
4. Search for anything unexpected:
   ```
   grep -rniE 'allowed-tools|disable-model-invocation|hooks:|\$ARGUMENTS' skills
   grep -rnE '[0-9]{12}' skills | grep -v 111122223333 | grep -v 123456789012
   find . -type f -perm -u+x -not -path './.git/*'
   ```
5. Validate the manifests: `python3 -m json.tool .claude-plugin/marketplace.json`, and `claude plugin validate .` if Claude Code is installed.

## Status

Version 0.1.0, three batches: ten skills. AWS only; `skills/aws-readonly-investigation/references/gcp-notes.md` and `skills/network-rules-review/references/gcp-notes.md` are placeholders and GCP commands are not written yet. ATT&CK technique IDs change between releases (cloud log tampering is now `T1685.002`, formerly `T1562.008`); the detection skill asks you to verify IDs against the current release. Commands and field names were checked against official documentation at the time of writing; cloud CLIs and provider schemas change, so verify against the version you run. Codex marketplace installation is untested. Contributions follow [AGENTS.md](AGENTS.md).

## License

MIT. See [LICENSE](LICENSE).
