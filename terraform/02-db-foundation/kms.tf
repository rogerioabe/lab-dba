resource "aws_kms_key" "db" {
  description             = "Lab: RDS storage and database secrets"
  enable_key_rotation     = true
  deletion_window_in_days = 7
}

resource "aws_kms_alias" "db" {
  name          = "alias/lab-db"
  target_key_id = aws_kms_key.db.key_id
}
