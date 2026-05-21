# =============================================================================
# observability.tf — CloudWatch Log Groups, Dashboards, Alarms, X-Ray
#
# "Observability" means you can answer these questions at any time:
#   - Is the system healthy? (dashboards + alarms)
#   - What happened when a problem occurred? (logs + X-Ray traces)
#   - Is performance degrading before it becomes an outage? (metrics + alarms)
#
# For Sofia: This replaces "fragmented logging and monitoring" with a single
# pane of glass in CloudWatch.
#
# For Ravi: All log groups are encrypted with the project CMK (GDPR Art.32).
# VPC Flow Logs + application logs together provide the audit trail he requires.
#
# For Elena: Alarms on ALB 5xx errors and RDS high CPU mean the team is
# alerted before customers complain — reducing mean-time-to-respond (MTTR).
# =============================================================================

# =============================================================================
# CloudWatch Log Groups
# Each component writes to its own log group for easier filtering.
# All log groups are encrypted with the project KMS CMK (GDPR Art.32).
# =============================================================================

# Application logs from the Java monolith
resource "aws_cloudwatch_log_group" "app" {
  name              = "/${var.project}/${var.environment}/application"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.main.arn  # GDPR Art.32 — logs encrypted at rest

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-logs-app"
  })
}

# VPC Flow Logs (created by vpc.tf, referenced here for the log group)
resource "aws_cloudwatch_log_group" "vpc_flow_logs" {
  name              = "/${var.project}/${var.environment}/vpc-flow-logs"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.main.arn  # GDPR Art.32 — network traffic data encrypted

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-logs-vpc-flow"
  })
}

# RDS Aurora logs (PostgreSQL slow query and audit logs)
resource "aws_cloudwatch_log_group" "rds" {
  name              = "/${var.project}/${var.environment}/rds/postgresql"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.main.arn  # GDPR Art.32 — DB query logs may contain PII

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-logs-rds"
  })
}

# CodeBuild build logs
resource "aws_cloudwatch_log_group" "codebuild" {
  name              = "/${var.project}/${var.environment}/codebuild"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.main.arn  # GDPR Art.32 — build logs may contain secrets

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-logs-codebuild"
  })
}

# =============================================================================
# SNS Topic for Alarms
# All CloudWatch alarms publish to this SNS topic.
# Subscriptions (email, PagerDuty, Slack) are added in the console —
# not in Terraform — to avoid storing email addresses in state files.
# =============================================================================

resource "aws_sns_topic" "alerts" {
  name              = "${local.name_prefix}-alerts"
  kms_master_key_id = aws_kms_key.main.arn  # GDPR Art.32 — alert messages encrypted

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alerts"
  })
}

# Email subscription (optional — set alarm_email variable to activate)
resource "aws_sns_topic_subscription" "alerts_email" {
  count     = var.alarm_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alarm_email
  # AWS sends a confirmation email — the subscriber must click the link to activate.
}

# =============================================================================
# CloudWatch Alarms
# Alarms watch metrics and trigger when thresholds are breached.
# They notify the team via SNS → email/PagerDuty/Slack.
#
# Start with these five critical alarms — expand after 30 days of baseline data.
# =============================================================================

# ALB 5xx errors: the application is returning server errors to users
resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "${local.name_prefix}-alb-5xx-errors"
  alarm_description   = "ALB is returning 5xx errors to users. Investigate application logs immediately."
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2     # 2 consecutive periods above threshold
  metric_name         = "HTTPCode_Target_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 60    # Check every 60 seconds
  statistic           = "Sum"
  threshold           = 10    # More than 10 errors per minute — tune after baseline
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.main.arn_suffix
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alarm-alb-5xx"
  })
}

# ALB target unhealthy hosts: EC2 instances are failing health checks
resource "aws_cloudwatch_metric_alarm" "alb_unhealthy_hosts" {
  alarm_name          = "${local.name_prefix}-alb-unhealthy-hosts"
  alarm_description   = "One or more EC2 instances are failing ALB health checks. Check application startup and /health endpoint."
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "UnHealthyHostCount"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Average"
  threshold           = 0     # Any unhealthy host is an alert
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.main.arn_suffix
    TargetGroup  = aws_lb_target_group.app.arn_suffix
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alarm-unhealthy-hosts"
  })
}

# EC2 High CPU: monolith is CPU-constrained (common before scaling kicks in)
resource "aws_cloudwatch_metric_alarm" "ec2_high_cpu" {
  alarm_name          = "${local.name_prefix}-ec2-high-cpu"
  alarm_description   = "ASG average CPU utilisation is high. Auto Scaling should resolve this — check if ASG is scaling correctly."
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3    # 3 consecutive periods (3 minutes)
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Average"
  threshold           = 80   # 80% CPU sustained for 3 minutes
  treat_missing_data  = "notBreaching"

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.monolith.name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alarm-ec2-cpu"
  })
}

# RDS Aurora High CPU: database is CPU-constrained
resource "aws_cloudwatch_metric_alarm" "rds_high_cpu" {
  alarm_name          = "${local.name_prefix}-rds-high-cpu"
  alarm_description   = "Aurora PostgreSQL writer CPU is high. Check for slow queries in RDS Performance Insights."
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 60
  statistic           = "Average"
  threshold           = 80
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBClusterIdentifier = aws_rds_cluster.aurora.cluster_identifier
    Role                = "WRITER"
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alarm-rds-cpu"
  })
}

# RDS Storage approaching limit: prevent unexpected database unavailability
resource "aws_cloudwatch_metric_alarm" "rds_storage_low" {
  alarm_name          = "${local.name_prefix}-rds-storage-low"
  alarm_description   = "Aurora free storage space is below 10GB. Aurora auto-scales storage but investigate unusual growth."
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "FreeLocalStorage"
  namespace           = "AWS/RDS"
  period              = 300  # Check every 5 minutes
  statistic           = "Average"
  threshold           = 10737418240  # 10 GB in bytes
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBClusterIdentifier = aws_rds_cluster.aurora.cluster_identifier
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alarm-rds-storage"
  })
}

# ElastiCache Redis high memory: cache is near eviction threshold
resource "aws_cloudwatch_metric_alarm" "redis_high_memory" {
  alarm_name          = "${local.name_prefix}-redis-high-memory"
  alarm_description   = "ElastiCache Redis memory utilisation is above 80%. Keys may be evicting — check Redis eviction policy and application cache usage."
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "DatabaseMemoryUsagePercentage"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  treat_missing_data  = "notBreaching"

  dimensions = {
    ReplicationGroupId = aws_elasticache_replication_group.redis.id
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alarm-redis-memory"
  })
}

# =============================================================================
# CloudWatch Dashboard
# A single-screen view of the Phase 1 system health.
# This is the "Phase 1 success criteria" dashboard that Elena requested:
# "CloudWatch dashboard showing monolith health."
# =============================================================================

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${local.name_prefix}-phase1-overview"

  dashboard_body = jsonencode({
    widgets = [
      # --- ALB Metrics Row ---
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 8
        height = 6
        properties = {
          title  = "ALB Request Count"
          region = var.aws_region
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", aws_lb.main.arn_suffix, { stat = "Sum", period = 60 }]
          ]
          view  = "timeSeries"
          yAxis = { left = { min = 0 } }
        }
      },
      {
        type   = "metric"
        x      = 8
        y      = 0
        width  = 8
        height = 6
        properties = {
          title  = "ALB 4xx / 5xx Errors"
          region = var.aws_region
          metrics = [
            ["AWS/ApplicationELB", "HTTPCode_Target_4XX_Count", "LoadBalancer", aws_lb.main.arn_suffix, { stat = "Sum", period = 60, color = "#FFA500", label = "4xx" }],
            ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", aws_lb.main.arn_suffix, { stat = "Sum", period = 60, color = "#FF0000", label = "5xx" }]
          ]
          view = "timeSeries"
        }
      },
      {
        type   = "metric"
        x      = 16
        y      = 0
        width  = 8
        height = 6
        properties = {
          title  = "ALB Target Response Time (ms)"
          region = var.aws_region
          metrics = [
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", aws_lb.main.arn_suffix, { stat = "p99", period = 60, label = "p99" }],
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", aws_lb.main.arn_suffix, { stat = "p50", period = 60, label = "p50" }]
          ]
          view = "timeSeries"
        }
      },
      # --- EC2 / ASG Row ---
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 8
        height = 6
        properties = {
          title  = "EC2 CPU Utilisation"
          region = var.aws_region
          metrics = [
            ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", aws_autoscaling_group.monolith.name, { stat = "Average", period = 60 }]
          ]
          view = "timeSeries"
          annotations = {
            horizontal = [{ value = 80, label = "Alarm threshold", color = "#FF0000" }]
          }
        }
      },
      {
        type   = "metric"
        x      = 8
        y      = 6
        width  = 8
        height = 6
        properties = {
          title  = "ASG Instance Count"
          region = var.aws_region
          metrics = [
            ["AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", aws_autoscaling_group.monolith.name, { stat = "Average", period = 60 }]
          ]
          view = "timeSeries"
        }
      },
      # --- RDS Row ---
      {
        type   = "metric"
        x      = 0
        y      = 12
        width  = 8
        height = 6
        properties = {
          title  = "Aurora CPU Utilisation"
          region = var.aws_region
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBClusterIdentifier", aws_rds_cluster.aurora.cluster_identifier, { stat = "Average", period = 60 }]
          ]
          view = "timeSeries"
        }
      },
      {
        type   = "metric"
        x      = 8
        y      = 12
        width  = 8
        height = 6
        properties = {
          title  = "Aurora DB Connections"
          region = var.aws_region
          metrics = [
            ["AWS/RDS", "DatabaseConnections", "DBClusterIdentifier", aws_rds_cluster.aurora.cluster_identifier, { stat = "Sum", period = 60 }]
          ]
          view = "timeSeries"
        }
      },
      # --- Redis Row ---
      {
        type   = "metric"
        x      = 0
        y      = 18
        width  = 8
        height = 6
        properties = {
          title  = "Redis Memory Utilisation %"
          region = var.aws_region
          metrics = [
            ["AWS/ElastiCache", "DatabaseMemoryUsagePercentage", "ReplicationGroupId", aws_elasticache_replication_group.redis.id, { stat = "Average", period = 60 }]
          ]
          view = "timeSeries"
          annotations = {
            horizontal = [{ value = 80, label = "Alarm threshold", color = "#FF0000" }]
          }
        }
      },
      {
        type   = "metric"
        x      = 8
        y      = 18
        width  = 8
        height = 6
        properties = {
          title  = "Redis Cache Hit Rate"
          region = var.aws_region
          metrics = [
            ["AWS/ElastiCache", "CacheHitRate", "ReplicationGroupId", aws_elasticache_replication_group.redis.id, { stat = "Average", period = 60 }]
          ]
          view = "timeSeries"
        }
      }
    ]
  })
}

# =============================================================================
# X-Ray Sampling Rule
# X-Ray records distributed traces — you can see exactly which code path
# was executed for any request, across all services.
#
# Sampling rule: record 5% of requests (or 1 per second minimum).
# Recording every request in prod would be expensive — sample enough to
# see patterns without paying for every trace.
# =============================================================================

resource "aws_xray_sampling_rule" "default" {
  rule_name      = "${local.name_prefix}-default"
  priority       = 9999    # Lower priority number = higher priority
  version        = 1
  reservoir_size = 1       # Always record at least 1 request per second
  fixed_rate     = 0.05    # Sample 5% of remaining requests
  url_path       = "*"     # Apply to all URL paths
  host           = "*"     # Apply to all hosts
  http_method    = "*"     # Apply to all HTTP methods
  service_type   = "*"     # Apply to all service types
  service_name   = "*"     # Apply to all service names
  resource_arn   = "*"

  tags = local.common_tags
}

# =============================================================================
# AWS Budgets Alert
# Sends an email alert when the Phase 1 infrastructure spend approaches
# a configurable monthly limit. Addresses Elena's "runaway cloud bill" concern.
#
# NOTE: aws_budgets_budget is an account-level resource, not region-specific.
# You may already have budgets defined. Review existing budgets in the console.
# =============================================================================

resource "aws_budgets_budget" "phase1_monthly" {
  name         = "${local.name_prefix}-monthly-budget"
  budget_type  = "COST"
  limit_amount = "5000"   # $5,000 USD/month — adjust to your target after cost review
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  # Dynamic notification blocks: the AWS provider rejects a notification block
  # with zero subscriber_email_addresses. Using dynamic blocks means notification
  # blocks are only emitted when alarm_email is set — avoiding an apply failure
  # when the variable is left empty.
  dynamic "notification" {
    for_each = var.alarm_email != "" ? [
      { threshold = 80,  label = "80% of monthly budget" },
      { threshold = 100, label = "100% — budget exceeded" }
    ] : []

    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value.threshold
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.alarm_email]
    }
  }
}
