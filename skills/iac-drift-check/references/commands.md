# Commands and queries for drift review

All commands below were checked against `terraform plan -help` (Terraform 1.13.5) and the HashiCorp documentation for the plan command and the JSON output format.

## Producing a refresh-only plan (human or CI runs it)

```
terraform plan -refresh-only -out=drift.tfplan
terraform show -json drift.tfplan > drift.json
terraform show -no-color drift.tfplan > drift.txt
```

Effects, state them when handing the command over:
- Contacts the provider APIs with the active credentials and reads every resource in the workspace.
- Takes the state lock for the duration of the plan unless `-lock=false` is passed. `-lock-timeout=DURATION` makes it retry for a lock before failing. `-lock=false` is dangerous if anyone may run commands against the same workspace; do not suggest it by default.
- Does not propose actions to undo external changes. It reports what differs between the recorded state and the remote objects. Only applying the plan records the refreshed values in state, and this skill never applies.
- `-refresh=false` is not allowed together with `-refresh-only`. `-target` limits the plan to the named objects and their dependencies and hides drift elsewhere.
- Needs the same variables and backend configuration the normal plan uses. Add `-var-file=FILE` the same way CI does.
- The saved plan and its JSON can contain plaintext secrets. Store them like state.

Exit codes with `-detailed-exitcode` are documented as 0 (empty diff), 1 (error), 2 (non-empty diff). The documentation does not say how refresh-only drift maps to these codes; unverified, so judge by the plan content, not by the exit code.

A normal `terraform plan` also reports external changes it found while refreshing (text section "Objects have changed outside of Terraform"; JSON `resource_drift`), then plans the configuration against the refreshed state.

## Reading the saved output (read-only)

`resource_drift` is an array. Each element has the same object structure as an item of `resource_changes`. `relevant_attributes` lists the sources of values contributing to changes in the plan and can filter drift that affected the plan result.

```
# every drifted resource with its actions
jq -r '.resource_drift[]? | [.address, (.change.actions | join("/"))] | @tsv' drift.json

# attributes that differ for one address (review the output before sharing; it may hold secrets)
jq --arg a 'aws_security_group.example' '.resource_drift[]? | select(.address==$a)
   | {before: .change.before, after: .change.after}' drift.json

# drift in a resource type of security interest
jq -r '.resource_drift[]? | select(.type | test("iam|security_group|kms|s3_bucket|cloudtrail")) | .address' drift.json

# did planning fail or complete
jq '{errored, applyable, complete}' drift.json
```

Compare `before` and `after` key by key; do not print whole objects when they hold sensitive leaves (`before_sensitive` and `after_sensitive` mark them with `true`).

## Comparing a supplied inventory with state (read-only)

```
terraform state list
```

`terraform state list` reads state and, with a remote backend, needs backend credentials. Run it only when the human has confirmed workspace and credentials. Compare identifiers (IDs, ARNs) from the inventory with those in `terraform show -json` of a saved plan or a state export the human supplies. Unmatched inventory items are "unmanaged candidates".

## Commands this skill never runs, and who may

| Command | Effect | Human or CI decides |
|---|---|---|
| `terraform apply` | Reverts the account to the configuration | Revert by apply |
| `terraform apply -refresh-only` | Writes the refreshed values into state | Accepting external changes into state |
| `terraform import ADDRESS ID` | Adds an existing object to state | Bringing an unmanaged resource under Terraform |
| `terraform state rm ADDRESS` | Forgets an object without destroying it | Stopping management |
| `terraform force-unlock LOCK_ID` | Releases a lock that may be held by a live run | Only after confirming the holder is gone |
