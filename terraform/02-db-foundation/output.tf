output "vpc_id" {
  value = aws_vpc.db.id
}

output "db_subnet_group_name" {
  value = aws_db_subnet_group.db.name
}

output "db_security_group_id" {
  value = aws_security_group.db.id
}

output "app_security_group_id" {
  value = aws_security_group.app.id
}

output "kms_key_arn" {
  value = aws_kms_key.db.arn
}

output "db_secret_arn" {
  value = aws_secretsmanager_secret.db_app.arn
}

output "app_role_arn" {
  value = aws_iam_role.app.arn
}

output "admin_instance_id" {
  value = aws_instance.admin.id
}

output "db_endpoint" {
  value = try(aws_db_instance.pg[0].address, null)
}

output "db_master_secret_arn" {
  value = try(aws_db_instance.pg[0].master_user_secret[0].secret_arn, null)
}

output "aurora_writer_endpoint" {
  value = aws_rds_cluster.aurora.endpoint
}

output "aurora_reader_endpoint" {
  value = aws_rds_cluster.aurora.reader_endpoint
}

output "aurora_master_secret_arn" {
  value = aws_rds_cluster.aurora.master_user_secret[0].secret_arn
}

output "alerts_topic_arn" {
  value = aws_sns_topic.db_alerts.arn
}

output "aurora_log_group" {
  value = aws_cloudwatch_log_group.aurora_pg.name
}
