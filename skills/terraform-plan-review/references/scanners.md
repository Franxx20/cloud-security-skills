# Optional policy scanners

Scanners complement the review; they never replace it, and the skill does not require them. Only read output a human already produced. Do not install or run them unless the human asks and approves.

| Tool | Typical use | Status note |
|---|---|---|
| Checkov | Static analysis of Terraform files and of plan JSON (`checkov -f plan.json`). Plan JSON is a single line when produced by `terraform show -json`, so findings may all report line 0; formatting with `jq .` first gives usable lines. A `--repo-root-for-plan-enrichment` option maps plan findings back to source files. | Actively used. Plan files can contain secrets: scan in a controlled pipeline. |
| Trivy (`trivy config DIR`) | Misconfiguration scanning of Terraform directories. | Successor to tfsec's rule set. Whether `trivy config` accepts plan JSON was not verified; check Trivy's documentation before relying on it. |
| tfsec | Former standalone Terraform scanner. | Superseded: the project's own materials direct users to Trivy and provide a tfsec-to-Trivy migration guide. Treat existing tfsec output as legacy; do not recommend it for new setups. |
| `terraform validate` / `terraform fmt -check` | Syntax and formatting checks, not security checks. | Part of Terraform itself. |

How to use scanner output in a review:
1. Treat each finding as a lead; confirm it against the plan or HCL yourself and mark it confirmed or unconfirmed.
2. Do not copy the scanner's severity; assign from `severity.md`.
3. Note which rules were skipped or suppressed (`#checkov:skip`, `#tfsec:ignore`, `.trivyignore`-style files): a suppression is an `info` finding that needs a stated reason.
4. State what the scanner cannot see: unknown values, cross-resource exposure, intent, and state drift.
