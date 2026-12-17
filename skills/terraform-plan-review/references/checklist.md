# Review checklist (AWS first)

Walk only the categories that match resource types present in the change. Attribute names are for the Terraform AWS provider; confirm them against the registry documentation for the pinned provider version before quoting one the plan does not show. Default severities are starting points: adjust with evidence (an internal-only CIDR is not a blocker, an unknown value cannot be rated).

## Contents

1. IAM
2. Network exposure
3. Data protection
4. Logging and detection
5. Secrets
6. Supply chain
7. Lifecycle risks
8. Cross-cutting checks

## 1. IAM

Resources: `aws_iam_role`, `aws_iam_policy`, `aws_iam_role_policy`, `aws_iam_user_policy`, `aws_iam_group_policy`, `*_policy_attachment`, `aws_iam_policy_document` (data), `aws_iam_user`, `aws_iam_access_key`, `aws_iam_openid_connect_provider`, service resource policies.

- **Wildcard actions**: `"Action": "*"`, `"s3:*"`, `"iam:*"`, `"sts:*"`, `"kms:*"` in an `Allow`. Default `blocker` for `*:*` or `iam:*` on `Resource: "*"`; `should-fix` for service-wide wildcards on scoped resources.
- **Wildcard resources**: `"Resource": "*"` on actions that support resource scoping.
- **Wildcard principals**: `"Principal": "*"` or `{"AWS": "*"}` in any resource policy or trust policy without a restricting `Condition` (`aws:SourceArn`, `aws:SourceAccount`, `aws:PrincipalOrgID`, `aws:SourceVpce`). Default `blocker`.
- **Trust policy changes** (`assume_role_policy`): who may assume the role now versus before; new account IDs; missing `sts:ExternalId` or equivalent for third parties; OIDC providers without `sub` and `aud` conditions (any repository or workflow could assume the role).
- **Privilege escalation paths**: `iam:PassRole` with `Resource: "*"`; `iam:CreatePolicyVersion`, `iam:SetDefaultPolicyVersion`, `iam:AttachRolePolicy`, `iam:PutRolePolicy`, `iam:UpdateAssumeRolePolicy`, `iam:CreateAccessKey`, `iam:CreateLoginProfile`; `sts:AssumeRole` on `*`; `lambda:UpdateFunctionCode` plus `iam:PassRole`.
- **New admin attachments**: `policy_arn` of `arn:aws:iam::aws:policy/AdministratorAccess` or other broad managed policies (for example `PowerUserAccess`, `IAMFullAccess`).
- **Cross-account access**: principals with account IDs other than the deploying account; `aws_iam_role` trust to external accounts; bucket, KMS, SNS, SQS, ECR, Lambda and secret resource policies granting other accounts.
- **Long-lived credentials**: new `aws_iam_user` with `aws_iam_access_key`. The key secret lands in state; prefer roles. `should-fix`.
- **Permissions boundaries and SCP interplay**: removal of `permissions_boundary` is a `should-fix` at least.
- **Deny removed**: deletion of a statement with `"Effect": "Deny"`.

## 2. Network exposure

Resources: `aws_security_group`, `aws_vpc_security_group_ingress_rule`, `aws_vpc_security_group_egress_rule`, `aws_security_group_rule`, `aws_network_acl`, `aws_network_acl_rule`, `aws_route`, `aws_route_table`, `aws_internet_gateway`, `aws_lb`, `aws_lb_listener`, `aws_instance`, `aws_db_instance`, `aws_eip`, `aws_vpc_endpoint`, firewall resources (`aws_networkfirewall_*`, `aws_wafv2_*`).

- **World-open ingress**: `cidr_blocks` containing `0.0.0.0/0` or `ipv6_cidr_blocks` containing `::/0` (inline `ingress`/`egress` blocks and `aws_security_group_rule`); `cidr_ipv4 = "0.0.0.0/0"` or `cidr_ipv6 = "::/0"` (`aws_vpc_security_group_ingress_rule`, with `ip_protocol`, `from_port`, `to_port`). `ip_protocol = "-1"` means all protocols and ports.
- **Sensitive ports** open beyond the intended audience: 22, 3389, 5432, 3306, 1433, 6379, 27017, 9200, 2375, 5900, 23. World-open to a sensitive port is `blocker`; world-open to 80/443 on an intended public front end is `info` or `should-fix` depending on the backend.
- **Wide private ranges**: `10.0.0.0/8`-style rules where a narrower range or a referenced security group would do. `nit` or `should-fix`.
- **Public addressing**: `associate_public_ip_address = true`, `aws_eip` attached to non-edge resources, `publicly_accessible = true` on databases, `aws_lb` with `internal = false`, `aws_lambda_function_url` with `authorization_type = "NONE"`, API Gateway methods with `authorization = "NONE"`.
- **Routes**: new `0.0.0.0/0` route to an internet gateway on a subnet that holds private workloads; peering and transit gateway routes that join networks of different trust levels.
- **NACL rules**: `rule_action = "allow"` with `cidr_block = "0.0.0.0/0"` for sensitive ports; removal or reordering of deny rules (rule numbers decide).
- **Load balancer listeners**: `protocol = "HTTP"` without a redirect to HTTPS; weak or missing `ssl_policy`; missing WAF association where the module convention requires one.
- **Instance metadata**: `metadata_options { http_tokens = "required" }` is the hardened setting; `optional` allows IMDSv1. `should-fix`.
- **Firewall and WAF changes**: rules removed, actions changed from `block` to `count` or `allow`, managed rule groups removed.
- **Egress**: `egress` of all protocols to `0.0.0.0/0` is the AWS default and usually `info`; note it for sensitive workloads.
- Inline `ingress`/`egress` blocks and standalone rule resources on the same security group can conflict; review the effective rule set.

## 3. Data protection

- **Encryption at rest**: `aws_db_instance` and `aws_rds_cluster` `storage_encrypted`; `aws_ebs_volume` `encrypted`; `root_block_device` and `ebs_block_device` `encrypted`; `aws_s3_bucket_server_side_encryption_configuration`; DynamoDB `server_side_encryption`; `aws_sqs_queue` and `aws_sns_topic` `kms_master_key_id`; EFS `encrypted`; log groups `kms_key_id`. Changing `storage_encrypted` on an existing database forces a new instance (replace): check data migration and `blocker` if no plan exists.
- **Encryption in transit**: listeners on HTTP; `aws_s3_bucket_policy` without a `aws:SecureTransport` deny where required; database parameter groups disabling forced TLS; CloudFront `viewer_protocol_policy = "allow-all"`.
- **KMS keys**: `aws_kms_key` `policy` granting `kms:*` to `*` or external accounts; `enable_key_rotation = false` on symmetric keys; `deletion_window_in_days` set to the minimum; deletion or replacement of a key that other resources use (data becomes unreadable). Key deletion with encrypted data in use is `blocker`.
- **Public buckets**: `aws_s3_bucket_public_access_block` with any of `block_public_acls`, `block_public_policy`, `ignore_public_acls`, `restrict_public_buckets` set to `false`, or the resource deleted; `aws_s3_bucket_acl` with `public-read` or `public-read-write`; bucket policy with `Principal` `*` and no condition; account-level public access block removed.
- **Bucket policies** (`aws_s3_bucket_policy` `policy`): wildcard principals, cross-account principals, `s3:*`, missing TLS requirement. Policy attributes are often unknown until apply; read the HCL.
- **Snapshots and images**: `aws_snapshot_create_volume_permission`, `aws_ami_launch_permission`, `aws_db_snapshot` sharing (`shared_accounts`), public AMIs or snapshots (`group = "all"`). Public sharing is `blocker`.
- **Backups**: `backup_retention_period = 0`, `skip_final_snapshot = true`, removal of `aws_backup_*` plans, S3 versioning disabled (`aws_s3_bucket_versioning` `status`), object lock removed.
- **Cross-region or cross-account replication** to destinations outside the expected trust boundary.

## 4. Logging and detection

- **CloudTrail**: `aws_cloudtrail` deleted, `enable_logging = false`, `is_multi_region_trail = false`, `include_global_service_events = false`, `enable_log_file_validation = false`, event selectors narrowed (management events or data events removed), destination bucket or `kms_key_id` changed, trail bucket policy loosened.
- **VPC flow logs**: `aws_flow_log` deleted or its destination changed.
- **AWS Config**: `aws_config_configuration_recorder` deleted, `aws_config_configuration_recorder_status` with `is_enabled = false`, recording group narrowed, delivery channel removed.
- **GuardDuty**: `aws_guardduty_detector` deleted or `enable = false`; protection features disabled (S3, EKS audit logs, malware protection, runtime monitoring) via the detector's `datasources` block or `aws_guardduty_detector_feature` (verify the attribute names for the pinned provider version); member or publishing destination removed.
- **Security Hub, Access Analyzer, Inspector, Macie**: `aws_securityhub_account`, `aws_accessanalyzer_analyzer`, standards subscriptions removed or disabled.
- **Log retention**: `retention_in_days` reduced; log group deleted; `aws_cloudwatch_log_group` `kms_key_id` removed; metric filters and alarms on root login, IAM changes, security group changes or CloudTrail changes removed.
- **Load balancer and API access logs**: disabled or destination changed.
- Removing or disabling any detection control is at least `should-fix`, and `blocker` when it removes the only audit trail (a sole multi-region trail, the only recorder).

## 5. Secrets

- **Plaintext in code or variables**: literal passwords, tokens or keys in `.tf`, `.tfvars` or variable `default` values. Report file and line; never the value.
- **Variables and outputs**: variables holding secrets without `sensitive = true`; outputs exposing secrets or private keys without `sensitive = true`. Note that `sensitive = true` hides CLI display only; state and plan JSON still contain the value.
- **User data and environment**: secrets in `user_data` or `user_data_base64`, Lambda `environment { variables }`, ECS container `environment` (use `secrets` with Secrets Manager or SSM Parameter Store references), CodeBuild environment variables.
- **Generated secrets**: `random_password`, `tls_private_key`, `aws_iam_access_key` store the secret in state. State must be encrypted and access-controlled; flag if the backend is unencrypted or unlocked (`backend "s3"` without `encrypt = true`).
- **Secrets Manager and SSM**: `aws_secretsmanager_secret_version` `secret_string` set from code; `aws_ssm_parameter` of `type = "String"` holding a secret instead of `SecureString`.
- **Secret policies**: resource policies on secrets or parameters granting wildcard or cross-account principals; rotation removed.

## 6. Supply chain

- **Provider pinning**: `required_providers` with no `version` constraint or an open range (`>= 0`); new providers added (`source` outside `hashicorp/` that is not a known partner); changes to `.terraform.lock.hcl` hashes without a matching version change.
- **Module sources**: `source` pointing at a branch (`?ref=main`), no `ref`, unpinned registry `version`, raw HTTP URLs, or a personal fork; local path modules changed in the same PR deserve their own review. Prefer a tag or commit SHA.
- **New external data sources** (`data "http"`, `data "external"`): they run or fetch at plan time. `external` executes a local program: `should-fix` at least, `blocker` if the program is not in the repository.
- **Provisioners and bootstrap**: `local-exec`, `remote-exec`, user data that downloads and runs scripts (`curl | sh`) from mutable URLs.
- **Terraform version constraint** (`required_version`) removed or loosened.
- Backend changes (new bucket, new account, removed locking) in `terraform { backend ... }`.

## 7. Lifecycle risks

- **`prevent_destroy` removed** from a `lifecycle` block on a stateful resource, in the same change that deletes or replaces it, is `blocker`.
- **`force_destroy = true`** on `aws_s3_bucket` (and similar) lets Terraform delete a non-empty bucket; new or newly true on a data bucket is `should-fix`, `blocker` if the plan also deletes it.
- **Replace of databases, volumes, queues, KMS keys, domains**: see Phase 3 of the skill. Check `deletion_protection`, `skip_final_snapshot`, `final_snapshot_identifier`, `backup_retention_period`.
- **`ignore_changes`** added on security-relevant attributes (policies, CIDRs, encryption): it hides drift from future plans. `should-fix`.
- **`create_before_destroy`** on resources with unique names or fixed IDs: can fail mid-apply and leave partial state.
- **`moved` and `removed` blocks** and state address changes: a `removed` block without `lifecycle { destroy = false }` destroys the real object; confirm intent.
- **`-target` plans**: the plan covers only part of the change; dependencies and drift are not shown.
- **Count and `for_each` changes**: re-indexing can destroy and recreate resources; check `previous_address` and replaces for index shifts.

## 8. Cross-cutting checks

- Tags used by access-control conditions (`aws:ResourceTag`, `aws:PrincipalTag`) changed or removed: they can silently widen or break access.
- Account, region or provider alias changed: resources may move to another account.
- Environment names: production resources appearing in a non-production plan or the reverse.
- Anything the plan hides (sensitive leaves, unknown values, modules not provided): list under "could not assess".
