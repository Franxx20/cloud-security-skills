# Plan JSON: fields and read-only queries

Produced by a human or CI with `terraform plan -out=tfplan` then `terraform show -json tfplan > plan.json` (`-no-color` is for text output). `terraform show -json` on a saved plan prints the plan, configuration and prior state together. The `terraform show` documentation says the plan must be created without `-refresh=false` for this to work as described; if the plan was made with it, say so in the report.

Warning: the JSON output contains sensitive values in plain text. Do not paste it, do not print secret leaves.

## Fields used by this skill

Top level (per the Terraform JSON output format documentation): `format_version`, `prior_state`, `configuration`, `planned_values`, `proposed_unknown`, `variables`, `resource_changes`, `resource_drift`, `relevant_attributes`, `output_changes`, `checks`, and the booleans `applyable`, `complete`, `errored`.

Each item of `resource_changes`:
- `address`, `module_address` (absent in the root module), `mode` (`managed` or `data`), `type`, `name`, `index`, `previous_address` (only if the address changed), `deposed` (only for deposed objects).
- `action_reason` (optional): for example `replace_because_tainted`, `replace_because_cannot_update`, `replace_by_request`, `delete_because_no_resource_config`, `read_because_config_unknown`.
- `change.actions`: exactly one of `["no-op"]`, `["create"]`, `["read"]`, `["update"]`, `["delete"]`, `["delete","create"]` (replace), `["create","delete"]` (replace, create first).
- `change.before` (absent for create), `change.after` (absent for delete).
- `change.after_unknown`: same shape as `after`; leaves that are `true` are unknown until apply; known leaves are omitted.
- `change.before_sensitive`, `change.after_sensitive`: same shape; leaves that are `true` are sensitive.
- `change.replace_paths`: attribute paths that forced the replace; omitted when not a replace.
- `change.importing`: present only for imports.

`output_changes` is an object keyed by output name with the same `change` shape (actions limited to create, update, delete).

`configuration.provider_config` lists provider configurations (`name`, `full_name`, `alias`, `expressions`); `configuration.module_calls` lists module calls with `resolved_source` and `expressions`. Version constraints and exact source strings are best read from the `.tf` files and `.terraform.lock.hcl`, not from the plan.

## Handy read-only queries (jq)

```
# every change that is not a no-op or read
jq -r '.resource_changes[] | select(.change.actions != ["no-op"] and .change.actions != ["read"])
       | [.address, (.change.actions | join("/")), (.action_reason // "")] | @tsv' plan.json

# deletes and replaces
jq -r '.resource_changes[] | select((.change.actions | index("delete")) != null) | .address' plan.json

# replaces with the forcing attribute paths
jq -c '.resource_changes[] | select(.change.actions == ["delete","create"] or .change.actions == ["create","delete"])
       | {address, reason: .action_reason, paths: .change.replace_paths}' plan.json

# one resource, before and after (check for sensitive leaves before printing!)
jq '.resource_changes[] | select(.address == "aws_s3_bucket.example") | .change | {actions, before, after}' plan.json

# unknown leaves for one resource
jq '.resource_changes[] | select(.address == "aws_iam_policy.example") | .change.after_unknown' plan.json

# output changes
jq '.output_changes' plan.json
```

If `jq` is unavailable, read the JSON directly with a file read and search for `"address"`.

## Reading a human-readable plan

Symbols: `+` create, `-` destroy, `~` update in place, `-/+` replace (destroy then create), `+/-` replace (create first), `<=` read, `(known after apply)` unknown, `# forces replacement` marks the argument that forced a replace, `(sensitive value)` hidden. Treat the plan's trailing summary line ("Plan: N to add, N to change, N to destroy") as a cross-check for your counts.
