variable "region" {
  description = "AWS region for the lab"
  type        = string
  default     = "eu-north-1"
}

variable "vpc_cidr" {
  description = "Address range of the lab VPC"
  type        = string
  default     = "10.20.0.0/16"
}
