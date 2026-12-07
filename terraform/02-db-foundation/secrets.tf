# Exists only during plan/apply: never written to state
ephemeral "random_password" "db" {
  length           = 24
  override_special = "!#%*()-_=+[]{}:?" # RDS rejects / @ " and space
}

resource "aws_secretsmanager_secret" "db_app" {
  name                    = "lab/aidb/app"
  description             = "Credentials of the application user of aidb"
  kms_key_id              = aws_kms_key.db.arn
  recovery_window_in_days = 0 # lab only: delete at once
}

resource "aws_secretsmanager_secret_version" "db_app" {
  secret_id = aws_secretsmanager_secret.db_app.id
  secret_string_wo = jsonencode({
    username = "app_user"
    password = ephemeral.random_password.db.result
  })
  secret_string_wo_version = 1 # bump to rotate the password
}
