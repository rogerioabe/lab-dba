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

## Checks

- no route `0.0.0.0/0` in the VPC;
- DB security group: one ingress rule, 5432 from `lab-app`;
- the password is in Secrets Manager and **not** in the Terraform state (`grep` count 0);
- IAM simulation: `GetSecretValue` allowed on this secret only, every other action denied.

Cost: a few cents (KMS key and secret prorated by the hour). No NAT gateway, no interface endpoints, no instances.
