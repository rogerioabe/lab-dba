resource "aws_sns_topic" "alerts" {
  name = "${local.prefix}-alerts"
}

locals {
  prefix = terraform.workspace == "default" ? "lab-advanced" : "lab-advanced-${terraform.workspace}"
  alarms = {
    cpu         = { metric = "CPUUtilization", statistic = "Average", threshold = 80 }
    connections = { metric = "DatabaseConnections", statistic = "Maximum", threshold = 400 }
  }
}

module "alarm" {
  source   = "./modules/db_alarm"
  for_each = local.alarms


  name      = "${local.prefix}-${each.key}"
  metric    = each.value.metric
  statistic = each.value.statistic
  threshold = each.value.threshold
  cluster   = "lab-aurora"
  topic_arn = aws_sns_topic.alerts.arn
}

# The alarms already exist: tell Terraform they only changed address
moved {
  from = aws_cloudwatch_metric_alarm.cpu
  to   = module.alarm["cpu"].aws_cloudwatch_metric_alarm.this
}

moved {
  from = aws_cloudwatch_metric_alarm.connections
  to   = module.alarm["connections"].aws_cloudwatch_metric_alarm.this
}
