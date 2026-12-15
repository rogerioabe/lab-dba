# 03-advanced — team-ready Terraform

| File | What it does |
| --- | --- |
| `backend.tf` | empty S3 backend; values come from the git-ignored `backend.hcl` |
| `alerts.tf` | SNS topic and two alarms through the local `db_alarm` module with `for_each`; `moved` blocks that turned the hand-written alarms into module instances without recreating them; names prefixed by workspace |
| `modules/db_alarm/` | one CloudWatch alarm with the house defaults (1-minute period, 3 of 5 datapoints, missing data not breaching) |
| `node.tf` | a small EC2 tagged `Role = pg_node`, found by the Ansible dynamic inventory |
| `inventory.aws_ec2.yml` | `amazon.aws.aws_ec2` inventory: groups instances by their `Role` tag |

## Lesson 27 checks

- state migrated from local to S3 with `init -migrate-state`; a second `plan` during an `apply` fails with "Error acquiring the state lock";
- `moved` turned two resources into `module.alarm["..."]` with 0 to add and 0 to destroy; without it, 2 to add and 2 to destroy;
- a topic created by hand imported with an `import` block and `-generate-config-out`, then released with `removed { destroy = false }`, still existing in AWS;
- workspace `dev`: same code, separate state under `env:/dev/`, then destroyed and deleted;
- `TF_LOG=DEBUG` shows the API calls behind a plan;
- the dynamic inventory puts the instance in `role_pg_node` from its tag.
