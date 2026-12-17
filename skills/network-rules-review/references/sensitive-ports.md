# Sensitive ports

Default listening ports of common services. A service can listen elsewhere, and a port can carry something else; use this table to decide which rules need a stated reason, not to prove what runs on a port. Treat any of these reachable from `0.0.0.0/0` or `::/0` as needing an explicit justification.

| Port | Protocol | Usually | Why it matters |
|---|---|---|---|
| 21 | TCP | FTP control | Cleartext credentials; legacy. |
| 22 | TCP | SSH | Remote administration; brute force and key theft target. |
| 23 | TCP | Telnet | Cleartext remote shell. |
| 25 | TCP | SMTP | Open relay, spam; outbound 25 is also an abuse signal. |
| 53 | TCP/UDP | DNS | Open resolvers amplify attacks; tunnelling when outbound. |
| 88, 389, 636 | TCP/UDP | Kerberos, LDAP, LDAPS | Directory services and credential material. |
| 111 | TCP/UDP | RPC portmapper | Service discovery for NFS and others. |
| 135, 139, 445 | TCP | Windows RPC, NetBIOS, SMB | File sharing; common lateral movement and ransomware path. |
| 161 | UDP | SNMP | Community strings; amplification. |
| 1433 | TCP | Microsoft SQL Server | Database. |
| 1434 | UDP | SQL Server browser | Instance discovery; amplification. |
| 1521 | TCP | Oracle listener | Database. |
| 2049 | TCP | NFS | File system exposure. |
| 2375, 2376 | TCP | Docker daemon (plain, TLS) | 2375 is unauthenticated control of the host. |
| 2379, 2380 | TCP | etcd | Cluster state and secrets. |
| 3306 | TCP | MySQL, MariaDB | Database. |
| 3389 | TCP | RDP | Remote desktop; brute force and exploit target. |
| 5432 | TCP | PostgreSQL | Database. |
| 5439 | TCP | Amazon Redshift (default) | Data warehouse. |
| 5601 | TCP | Kibana, OpenSearch Dashboards | Admin UI to data stores. |
| 5672 | TCP | AMQP | Message broker. |
| 5900 | TCP | VNC | Remote desktop, often weak authentication. |
| 5985, 5986 | TCP | WinRM (HTTP, HTTPS) | Remote command execution on Windows. |
| 6379 | TCP | Redis | Frequently deployed without authentication. |
| 6443 | TCP | Kubernetes API server | Cluster control plane. |
| 9092 | TCP | Kafka | Message broker. |
| 9200, 9300 | TCP | Elasticsearch, OpenSearch (HTTP, transport) | Often unauthenticated data stores. |
| 10250 | TCP | Kubelet API | Command execution on nodes. |
| 11211 | TCP/UDP | Memcached | No authentication by default; UDP amplification. |
| 27017 | TCP | MongoDB | Frequently deployed without authentication. |

## Judging a finding on these ports

- Source `0.0.0.0/0` or `::/0` on an administrative port (22, 23, 3389, 5900, 5985, 5986, 2375, 6443, 10250) with an established path: `blocker`.
- The same on a database or data-store port (1433, 1521, 3306, 5432, 5439, 6379, 9200, 11211, 27017) with an established path: `blocker`.
- The same with the path not established (no public address or no route): `should-fix`, stating the missing hop.
- A wide range that includes these ports (for example `0-65535`, `1024-65535`, or protocol `-1`) counts as exposing every port in it.
- Ports 80 and 443 open to the internet are normal for a public service. Check that the target is meant to be public and that a load balancer or WAF sits in front where one is expected.
- A source that is a corporate CIDR or a bastion group is a different finding from the internet; assess the width of that CIDR separately.
- Port numbers alone do not identify an SSH server on 22 or a web server on 8080; if it matters, name how the service on the port would be confirmed.
