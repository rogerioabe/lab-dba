variable "pitr_restore_time" {
  description = "UTC timestamp to restore lab-pg to (RFC3339)"
  type        = string
  default     = null
}

# Created only when a restore time is given
resource "aws_db_instance" "restored" {
  count = var.pitr_restore_time == null ? 0 : 1

  identifier     = "lab-pg-restored"
  instance_class = "db.t4g.micro"

  restore_to_point_in_time {
    source_db_instance_identifier = aws_db_instance.pg[0].identifier
    restore_time                  = var.pitr_restore_time
  }

  kms_key_id                          = aws_kms_key.db.arn
  db_subnet_group_name                = aws_db_subnet_group.db.name
  vpc_security_group_ids              = [aws_security_group.db.id]
  publicly_accessible                 = false
  parameter_group_name                = aws_db_parameter_group.pg.name
  iam_database_authentication_enabled = true

  skip_final_snapshot = true
  apply_immediately   = true
}

output "restored_endpoint" {
  value = try(aws_db_instance.restored[0].address, null)
}
