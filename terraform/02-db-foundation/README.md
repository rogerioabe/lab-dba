# 02 — Database foundation on AWS

Everything an RDS PostgreSQL instance needs before it exists, by Terraform:
private network in two AZs, security groups, a customer managed KMS key,
the application credentials in Secrets Manager and a least-privilege IAM role.

| File | Creates |
| --- | --- |
| `network.tf` | VPC, app and DB subnets (two AZs), private route table, DB subnet group |
| `security.tf` | `lab-app` and `lab-db` security groups; 5432 only from `lab-app` |
| `kms.tf` | customer managed key with rotation, alias `alias/lab-db` |
| `secrets.tf` | ephemeral password, secret `lab/aidb/app` written with a write-only argument |
| `iam.tf` | `lab-app-role`: EC2 trust, `GetSecretValue` on one secret, `kms:Decrypt` via Secrets Manager only |
| `access.tf` | admin host without public IP, SSM interface endpoints, instance profile |
| `rds.tf` | parameter group (`rds.force_ssl`), RDS PostgreSQL 18 (only with `enable_rds = true`): private, encrypted with our key, managed master password, IAM auth |
| `aurora.tf` | Aurora PostgreSQL 18 Serverless v2 cluster (0–4 ACU, auto-pause): writer and reader in two AZs, encrypted with our key, managed master password, `rds.force_ssl`, slow-query log, log export, Database Insights (standard).|
| `monitoring.tf` | SNS topic with e-mail alerts, CloudWatch alarms (writer CPU, connections, ACU ceiling, reader lag) using the cluster + role dimensions, RDS event subscription, log groups with retention, Enhanced Monitoring role |
| `restore.tf` | point-in-time restore as code (`count` driven by `pitr_restore_time`) |

## Checks

- no route `0.0.0.0/0` in the VPC;
- DB security group: one ingress rule, 5432 from `lab-app`;
- the password is in Secrets Manager and **not** in the Terraform state (`grep` count 0);
- IAM simulation: `GetSecretValue` allowed on this secret only, every other action denied.

Cost: a few cents (KMS key and secret prorated by the hour). No NAT gateway, no interface endpoints, no instances.

## Lesson 22 checks

- access only through a Session Manager tunnel; TLS `verify-full` kept with `host` + `hostaddr`;
- `pgadmin` is not a superuser (member of `rds_superuser`);
- a connection without TLS is refused (`rds.force_ssl = 1`);
- master password managed by RDS in Secrets Manager, rotation every 7 days;
- IAM authentication with a 15-minute token for `app_iam`;
- PITR: a dropped table restored as code (`terraform apply -var pitr_restore_time=...`);
- a manual snapshot survives `terraform destroy` and must be deleted by hand.

## Lesson 23 checks

- the RDS instance from lesson 22 is off by default (`enable_rds = false`);
- Aurora cluster with writer and reader in two AZs; the second instance depends on the first, so the writer is predictable;
- shared storage: rows written on the writer are read on the reader at once, with no copy;
- failover with `aws rds failover-db-cluster`: the cluster endpoint follows the new writer, no data lost;
- Serverless v2: capacity rises under `pgbench`, the tier-1 reader follows the writer, both pause at 0 ACU when idle, first connection after a pause takes about 15 s.

## Lesson 24 checks

- the alert e-mail comes from `TF_VAR_alert_email`, never from a committed file;
- log groups are created by Terraform before RDS, with 3-day retention, and destroyed with the rest;
- a 2-second statement shows up in the exported PostgreSQL log (`log_min_duration_statement = 1000`);
- 20 idle sessions fire the connections alarm and the e-mail arrives; it goes back to OK on its own;
- server-side CPU load fires the writer CPU alarm; Database Insights shows the load by wait and the top SQL;
- Enhanced Monitoring shows the busiest postgres processes;
- a forced failover sends RDS event e-mails, and the CPU alarm follows the new writer because it uses `Role = WRITER`.
