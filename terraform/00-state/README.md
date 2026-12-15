# 00-state — bucket for remote Terraform state

S3 bucket that stores the state of the other folders: versioning, AES256 encryption, public access blocked, TLS-only policy and `prevent_destroy`. Its own state stays local (it can't live in the bucket it creates). Locking uses the native S3 lock file (`use_lockfile = true`, Terraform 1.10+).

Other folders use a partial backend: `backend "s3" {}` in code and the real values in a git-ignored `backend.hcl`, passed with `terraform init -backend-config=backend.hcl`.
