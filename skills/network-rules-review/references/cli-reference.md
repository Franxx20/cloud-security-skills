# Read-only command reference

Placeholders: `PROFILE`, `REGION`, account `111122223333`. Pass `--profile PROFILE --region REGION` on every command. Every command and filter name below was checked against local `aws <service> <command> help` output (AWS CLI v2). Add `--no-cli-pager` when piping.

## Contents

1. EC2: security groups
2. EC2: network ACLs, routes, interfaces
3. Paths beyond the VPC
4. AWS Network Firewall
5. AWS WAF (wafv2)
6. What starts server-side state

## 1. Security groups

```
# every rule of one group, ingress only, with the fields that matter
aws ec2 describe-security-group-rules --profile PROFILE --region REGION \
  --filters Name=group-id,Values=sg-0123456789abcdef0 \
  --query 'SecurityGroupRules[?IsEgress==`false`].[SecurityGroupRuleId,IpProtocol,FromPort,ToPort,CidrIpv4,CidrIpv6,ReferencedGroupInfo.GroupId,PrefixListId,Description]'

# groups that allow a given CIDR inbound (quote the IPv6 one separately)
aws ec2 describe-security-groups --profile PROFILE --region REGION \
  --filters Name=ip-permission.cidr,Values=0.0.0.0/0 \
  --query 'SecurityGroups[].[GroupId,GroupName,VpcId]'
aws ec2 describe-security-groups --profile PROFILE --region REGION \
  --filters Name=ip-permission.ipv6-cidr,Values=::/0 \
  --query 'SecurityGroups[].[GroupId,GroupName,VpcId]'

# who uses a group: network interfaces carrying it
aws ec2 describe-network-interfaces --profile PROFILE --region REGION \
  --filters Name=group-id,Values=sg-0123456789abcdef0 \
  --query 'NetworkInterfaces[].[NetworkInterfaceId,Description,SubnetId,Association.PublicIp,Attachment.InstanceId]'

# groups that reference this group, and stale rules in a VPC
aws ec2 describe-security-group-references --profile PROFILE --region REGION --group-id sg-0123456789abcdef0
aws ec2 describe-stale-security-groups --profile PROFILE --region REGION --vpc-id vpc-0123456789abcdef0
```

Notes:
- `ip-permission.cidr`, `ip-permission.ipv6-cidr`, `ip-permission.from-port`, `ip-permission.to-port` and `ip-permission.protocol` are valid `describe-security-groups` filters. Egress has `egress.ip-permission.*` equivalents.
- Protocol `-1` means all protocols; in that case `FromPort` and `ToPort` are absent or `-1`.
- `describe-security-group-references` and `describe-stale-security-groups` cover groups related across peering, transit gateway or security group VPC associations. Stale means the referenced group was deleted or the connection was removed.
- A prefix list in a rule (`PrefixListId`) hides CIDRs; read it with `aws ec2 get-managed-prefix-list-entries --prefix-list-id pl-0123456789abcdef0`.

## 2. Network ACLs, routes, interfaces

```
aws ec2 describe-network-acls --profile PROFILE --region REGION \
  --filters Name=association.subnet-id,Values=subnet-0123456789abcdef0 \
  --query 'NetworkAcls[].[NetworkAclId,IsDefault,Entries[].[RuleNumber,Egress,Protocol,RuleAction,CidrBlock,Ipv6CidrBlock,PortRange.From,PortRange.To]]'

aws ec2 describe-route-tables --profile PROFILE --region REGION \
  --filters Name=association.subnet-id,Values=subnet-0123456789abcdef0 \
  --query 'RouteTables[].Routes[].[DestinationCidrBlock,DestinationIpv6CidrBlock,GatewayId,NatGatewayId,TransitGatewayId,VpcPeeringConnectionId,State]'

# the main route table for a VPC, used by subnets with no explicit association
aws ec2 describe-route-tables --profile PROFILE --region REGION \
  --filters Name=vpc-id,Values=vpc-0123456789abcdef0 Name=association.main,Values=true

aws ec2 describe-network-interfaces --profile PROFILE --region REGION \
  --filters Name=subnet-id,Values=subnet-0123456789abcdef0 \
  --query 'NetworkInterfaces[].[NetworkInterfaceId,Association.PublicIp,Groups[].GroupId,Description]'
```

Notes:
- In a NACL, `Protocol` is a protocol number as a string (`-1` is all, `6` TCP, `17` UDP, `1` ICMP). The last entry shown with rule number 32767 is the implicit deny.
- A route with `GatewayId` starting `igw-` is an internet gateway route; `nat-` is a NAT gateway (outbound only); `vgw-` a virtual private gateway; `local` is the VPC range.
- If a subnet has no association, the first command returns nothing; use the main route table query.

## 3. Paths beyond the VPC

```
aws ec2 describe-internet-gateways --profile PROFILE --region REGION
aws ec2 describe-nat-gateways --profile PROFILE --region REGION
aws ec2 describe-vpc-peering-connections --profile PROFILE --region REGION
aws ec2 describe-transit-gateway-attachments --profile PROFILE --region REGION
aws ec2 describe-vpc-endpoints --profile PROFILE --region REGION
aws elbv2 describe-load-balancers --profile PROFILE --region REGION \
  --query 'LoadBalancers[].[LoadBalancerArn,Scheme,SecurityGroups]'
aws ec2 describe-flow-logs --profile PROFILE --region REGION
```

- Transit gateway routes: `aws ec2 search-transit-gateway-routes --transit-gateway-route-table-id tgw-rtb-0123456789abcdef0 --filters Name=state,Values=active`. The `--filters` argument is required; valid names include `state` (`active` or `blackhole`), `type` (`propagated` or `static`) and the `route-search.*` filters.
- `describe-flow-logs` shows whether flow logs exist for a VPC, subnet or ENI and where they go. Reading the flow log data itself is a log query; name the log group and window before running it.

## 4. AWS Network Firewall

```
aws network-firewall list-firewalls --profile PROFILE --region REGION
aws network-firewall describe-firewall --profile PROFILE --region REGION --firewall-name example-firewall
aws network-firewall describe-firewall-policy --profile PROFILE --region REGION --firewall-policy-name example-policy
aws network-firewall list-rule-groups --profile PROFILE --region REGION
aws network-firewall describe-rule-group --profile PROFILE --region REGION --rule-group-name example-rules --type STATEFUL
aws network-firewall describe-logging-configuration --profile PROFILE --region REGION --firewall-name example-firewall
```

What to read in the output:
- Policy: `StatelessDefaultActions` and `StatelessFragmentDefaultActions` (standard values `aws:pass`, `aws:drop`, `aws:forward_to_sfe`), the referenced stateless and stateful rule groups with their priorities, `StatefulDefaultActions` (only valid with strict order: `aws:drop_strict`, `aws:drop_established`, `aws:alert_strict`, `aws:alert_established`), and `StatefulEngineOptions.RuleOrder` (`DEFAULT_ACTION_ORDER` or `STRICT_ORDER`).
- Rule group: `RulesSource` (a rules string, a domain list with `GeneratedRulesType` and targets, or stateless rules with `Priority`), rule `Action` values (`PASS`, `DROP`, `ALERT`, `REJECT`), and `StatefulRuleOptions`.
- Processing model: the stateless engine inspects each packet first, in priority order, stopping at the first match; the stateful engine inspects packets in flow context. With default action order, stateful rules are evaluated by action (pass, then drop, reject, alert) and a pass match stops evaluation for the flow; with strict order they are evaluated by rule group priority and then rule order.
- `describe-rule-group` takes `--type STATELESS` or `--type STATEFUL` when no ARN is given. An `--analyze-rule-group` option exists; this skill does not rely on it.

## 5. AWS WAF (wafv2)

Scope matters: regional resources (load balancers, API Gateway, and similar) use `--scope REGIONAL` in the resource's region; CloudFront uses `--scope CLOUDFRONT` and the Region `us-east-1`.

```
aws wafv2 list-web-acls --profile PROFILE --region REGION --scope REGIONAL
aws wafv2 list-web-acls --profile PROFILE --region us-east-1 --scope CLOUDFRONT

aws wafv2 get-web-acl --profile PROFILE --region REGION --scope REGIONAL \
  --name example-acl --id a1b2c3d4-5678-90ab-cdef-EXAMPLE11111

aws wafv2 get-web-acl-for-resource --profile PROFILE --region REGION \
  --resource-arn arn:aws:elasticloadbalancing:REGION:111122223333:loadbalancer/app/example/0123456789abcdef
aws wafv2 list-resources-for-web-acl --profile PROFILE --region REGION \
  --web-acl-arn WEB-ACL-ARN
aws wafv2 get-logging-configuration --profile PROFILE --region REGION --resource-arn WEB-ACL-ARN
aws wafv2 list-rule-groups --profile PROFILE --region REGION --scope REGIONAL
```

What to read in `get-web-acl`: `WebACL.DefaultAction` (`Allow` or `Block`); each entry of `Rules` with `Priority` (lower evaluated first), `Action` (`Allow`, `Block`, `Count`, `Captcha`, `Challenge`) or, for rule group references, `OverrideAction` (`None` or `Count`) and `RuleActionOverrides`; `Statement` types such as `ManagedRuleGroupStatement`, `RateBasedStatement` (limit, `EvaluationWindowSec`, `AggregateKeyType`, optional `ScopeDownStatement`); and `VisibilityConfig` (metrics and sampled requests). The `get-logging-configuration` call returns an error when logging is not configured; report that as "logging not enabled".

## 6. What starts server-side state (do not run without approval)

- `ec2 start-network-insights-analysis` and `ec2 create-network-insights-path`: create Reachability Analyzer resources. Existing results are readable with `ec2 describe-network-insights-paths` and `ec2 describe-network-insights-analyses`.
- `ec2 create-flow-logs`: creates a flow log.
- Any `create-*`, `update-*`, `associate-*` or `modify-*` call.
- `logs start-query` over flow logs creates a stored query result and is billed by data scanned; state the group and window first.
