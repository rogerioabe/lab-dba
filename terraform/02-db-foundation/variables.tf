variable "region" {
  description = "AWS region (the project's home region)"
  type        = string
  default     = "eu-north-1"
}

variable "vpc_cidr" {
  description = "CIDR block of the database VPC"
  type        = string
  default     = "10.21.0.0/16"
}

variable "enable_rds" {
  description = "Create the RDS PostgreSQL instance from lesson 22"
  type        = bool
  default     = false
}

variable "aurora_engine_version" {
  description = "Aurora PostgreSQL engine version"
  type        = string
  default     = "18.6"
}

variable "alert_email" {
  description = "E-mail that receives database alerts (set with TF_VAR_alert_email)"
  type        = string
}
