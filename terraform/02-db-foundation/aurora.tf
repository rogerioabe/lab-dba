resource "aws_rds_cluster_parameter_group" "aurora" {
  name   = "lab-aurora-pg18"
  family = "aurora-postgresql18"

  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "pending-reboot"
  }
  parameter {
    name         = "log_min_duration_statement"
    value        = "1000" # log every statement slower than 1 second
    apply_method = "immediate"
  }
}

resource "aws_rds_cluster" "aurora" {
  cluster_identifier = "lab-aurora"
  engine             = "aurora-postgresql"
  engine_mode        = "provisioned" # Serverless v2 runs in "provisioned" mode
  engine_version     = var.aurora_engine_version
  database_name      = "labdb"

  master_username                     = "pgadmin"
  manage_master_user_password         = true
  master_user_secret_kms_key_id       = aws_kms_key.db.arn
  iam_database_authentication_enabled = true

  storage_encrypted = true
  kms_key_id        = aws_kms_key.db.arn

  db_subnet_group_name            = aws_db_subnet_group.db.name
  vpc_security_group_ids          = [aws_security_group.db.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.aurora.name

  serverlessv2_scaling_configuration {
    min_capacity             = 0   # 0 = pause when idle
    max_capacity             = 4   # Free plan limit
    seconds_until_auto_pause = 300 # 5 minutes without connections
  }

  backup_retention_period = 1
  copy_tags_to_snapshot   = true

  # Observability (lesson 24)
  enabled_cloudwatch_logs_exports = ["postgresql"]
  performance_insights_enabled    = true
  database_insights_mode          = "standard"

  depends_on = [aws_cloudwatch_log_group.aurora_pg]
  # Lab only. In production: deletion_protection = true and a final snapshot.
  deletion_protection = false
  skip_final_snapshot = true
  apply_immediately   = true
}

resource "aws_rds_cluster_instance" "writer" {
  identifier          = "lab-aurora-1"
  cluster_identifier  = aws_rds_cluster.aurora.id
  engine              = aws_rds_cluster.aurora.engine
  engine_version      = aws_rds_cluster.aurora.engine_version
  instance_class      = "db.serverless"
  availability_zone   = data.aws_availability_zones.available.names[0]
  promotion_tier      = 0
  monitoring_interval = 60
  monitoring_role_arn = aws_iam_role.rds_monitoring.arn
  apply_immediately   = true
  depends_on          = [aws_cloudwatch_log_group.rds_os_metrics, aws_iam_role_policy_attachment.rds_monitoring]
}

resource "aws_rds_cluster_instance" "reader" {
  identifier          = "lab-aurora-2"
  cluster_identifier  = aws_rds_cluster.aurora.id
  engine              = aws_rds_cluster.aurora.engine
  engine_version      = aws_rds_cluster.aurora.engine_version
  instance_class      = "db.serverless"
  availability_zone   = data.aws_availability_zones.available.names[1]
  promotion_tier      = 1
  monitoring_interval = 60
  monitoring_role_arn = aws_iam_role.rds_monitoring.arn
  apply_immediately   = true

  # The first instance to join the cluster becomes the writer.
  # Without this, Terraform creates both at the same time and either one may win.
  depends_on = [aws_rds_cluster_instance.writer, aws_cloudwatch_log_group.rds_os_metrics]
}
