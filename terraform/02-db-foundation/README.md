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
| `rds.tf` | parameter group (`rds.force_ssl`), RDS PostgreSQL 18: private, encrypted with our key, managed master password, IAM auth |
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
