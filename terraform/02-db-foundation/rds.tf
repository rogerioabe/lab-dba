resource "aws_db_parameter_group" "pg" {
  name   = "lab-pg18"
  family = "postgres18"

  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "pending-reboot" # safe whether static or dynamic; a new instance boots with it
  }

  parameter {
    name  = "idle_in_transaction_session_timeout"
    value = "300000" # 10 minutes, in ms (dynamic: no reboot)
  }
}

resource "aws_db_instance" "pg" {
  count          = var.enable_rds ? 1 : 0
  identifier     = "lab-pg"
  engine         = "postgres"
  engine_version = "18"
  instance_class = "db.t4g.micro"

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true
  kms_key_id        = aws_kms_key.db.arn

  db_subnet_group_name   = aws_db_subnet_group.db.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  parameter_group_name   = aws_db_parameter_group.pg.name

  username                            = "pgadmin"
  manage_master_user_password         = true
  master_user_secret_kms_key_id       = aws_kms_key.db.arn
  iam_database_authentication_enabled = true

  backup_retention_period = 1
  multi_az                = false
  copy_tags_to_snapshot   = true

  # Lab only. In production: deletion_protection = true and a final snapshot.
  deletion_protection = false
  skip_final_snapshot = true
  apply_immediately   = true
}
