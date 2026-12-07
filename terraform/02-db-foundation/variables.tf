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
