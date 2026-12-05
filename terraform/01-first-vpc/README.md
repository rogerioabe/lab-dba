# 01 — First VPC with Terraform

A VPC (`10.20.0.0/16`) with two private subnets in two availability zones, where the databases
of the next lessons will live. No internet gateway: nothing here is reachable from the internet.

## Credentials: no access keys

The AWS CLI signs in with the console user (`aws login --remote --profile lab`, short-term
credentials refreshed for up to 12 hours). The `tf` profile bridges them to Terraform:

```ini
[profile tf]
region = eu-north-1
credential_process = aws configure export-credentials --profile lab --format process
```

## Run

```bash
terraform init && terraform plan
terraform apply
terraform destroy   # at the end of every session
```

## What this lesson exercised

- Workflow: `fmt`, `init`, `validate`, `plan`, `apply`, `destroy`; the lock file is versioned, the state is not.
- An in-place update (`~`, a tag), a forced replacement (`-/+`, a subnet CIDR) seen in the plan and not applied,
  and drift (a tag changed outside Terraform) detected with `plan -refresh-only` and reverted by `apply`.
