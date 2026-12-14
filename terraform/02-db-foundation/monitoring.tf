# ---------- Where alerts go ----------
resource "aws_sns_topic" "db_alerts" {
  name = "lab-db-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.db_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# ---------- Logs, created before RDS so we control retention ----------
resource "aws_cloudwatch_log_group" "aurora_pg" {
  name              = "/aws/rds/cluster/lab-aurora/postgresql"
  retention_in_days = 3
}

resource "aws_cloudwatch_log_group" "rds_os_metrics" {
  name              = "RDSOSMetrics"
  retention_in_days = 3
}

# ---------- Enhanced Monitoring role ----------
resource "aws_iam_role" "rds_monitoring" {
  name = "lab-rds-monitoring"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "monitoring.rds.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "rds_monitoring" {
  role       = aws_iam_role.rds_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

# ---------- RDS events: failover and failure ----------
resource "aws_db_event_subscription" "aurora" {
  name             = "lab-aurora-events"
  sns_topic        = aws_sns_topic.db_alerts.arn
  source_type      = "db-cluster"
  source_ids       = [aws_rds_cluster.aurora.id]
  event_categories = ["failover", "failure", "notification"]
}

# ---------- Alarms ----------
resource "aws_cloudwatch_metric_alarm" "writer_cpu" {
  alarm_name        = "lab-aurora-writer-cpu"
  alarm_description = "Writer CPU above 60% in 2 of the last 2 minutes"
  namespace         = "AWS/RDS"
  metric_name       = "CPUUtilization"
  dimensions = {
    DBClusterIdentifier = aws_rds_cluster.aurora.cluster_identifier
    Role                = "WRITER"
  }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  threshold           = 60
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching" # a paused instance sends no data
  alarm_actions       = [aws_sns_topic.db_alerts.arn]
  ok_actions          = [aws_sns_topic.db_alerts.arn]
}

resource "aws_cloudwatch_metric_alarm" "writer_connections" {
  alarm_name        = "lab-aurora-writer-connections"
  alarm_description = "More than 15 connections on the writer"
  namespace         = "AWS/RDS"
  metric_name       = "DatabaseConnections"
  dimensions = {
    DBClusterIdentifier = aws_rds_cluster.aurora.cluster_identifier
    Role                = "WRITER"
  }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 15
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.db_alerts.arn]
  ok_actions          = [aws_sns_topic.db_alerts.arn]
}

resource "aws_cloudwatch_metric_alarm" "writer_acu" {
  alarm_name        = "lab-aurora-writer-acu"
  alarm_description = "Writer above 90% of the maximum ACUs"
  namespace         = "AWS/RDS"
  metric_name       = "ACUUtilization"
  dimensions = {
    DBClusterIdentifier = aws_rds_cluster.aurora.cluster_identifier
    Role                = "WRITER"
  }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  threshold           = 90
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.db_alerts.arn]
  ok_actions          = [aws_sns_topic.db_alerts.arn]
}

resource "aws_cloudwatch_metric_alarm" "reader_lag" {
  alarm_name        = "lab-aurora-reader-lag"
  alarm_description = "A reader is more than 1 second behind the writer"
  namespace         = "AWS/RDS"
  metric_name       = "AuroraReplicaLag"
  dimensions = {
    DBClusterIdentifier = aws_rds_cluster.aurora.cluster_identifier
    Role                = "READER"
  }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  threshold           = 1000 # milliseconds
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.db_alerts.arn]
  ok_actions          = [aws_sns_topic.db_alerts.arn]
}
