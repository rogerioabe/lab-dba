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
