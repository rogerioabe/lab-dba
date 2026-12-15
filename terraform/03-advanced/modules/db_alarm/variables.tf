variable "name" {
  description = "Alarm name"
  type        = string
}

variable "metric" {
  description = "Metric name in the AWS/RDS namespace"
  type        = string
}

variable "statistic" {
  description = "Average, Maximum, ..."
  type        = string
  default     = "Average"
}

variable "threshold" {
  description = "Alarm when the metric is greater than this"
  type        = number
}

variable "cluster" {
  description = "Aurora cluster identifier"
  type        = string
}

variable "topic_arn" {
  description = "SNS topic that receives the alarm"
  type        = string
}
