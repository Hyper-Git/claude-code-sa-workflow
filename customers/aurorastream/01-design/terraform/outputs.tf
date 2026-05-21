# =============================================================================
# outputs.tf — Key resource attributes exported after terraform apply
#
# Outputs are how Terraform "returns" values after provisioning.
# They appear in the terminal after "terraform apply" and can be queried with
# "terraform output <name>".
#
# Usage examples:
#   terraform output alb_dns_name     → hostname to point your DNS record at
#   terraform output aurora_endpoint  → connection string hostname for the app
#   terraform output redis_endpoint   → Redis hostname for the app config
# =============================================================================

# =============================================================================
# Networking
# =============================================================================

output "vpc_id" {
  description = "VPC ID. Use this to reference the VPC when creating additional resources outside this Terraform configuration."
  value       = aws_vpc.main.id
}

output "vpc_cidr" {
  description = "VPC CIDR block. Useful for configuring security group ingress rules in external resources."
  value       = aws_vpc.main.cidr_block
}

output "public_subnet_ids" {
  description = "IDs of the public subnets (one per AZ). ALB and NAT Gateways live here."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs of the private subnets (one per AZ). EC2 monolith instances live here."
  value       = aws_subnet.private[*].id
}

output "data_subnet_ids" {
  description = "IDs of the data subnets (one per AZ). Aurora and ElastiCache live here."
  value       = aws_subnet.data[*].id
}

# =============================================================================
# Load Balancer
# =============================================================================

output "alb_dns_name" {
  description = "ALB DNS hostname. Create a CNAME record in your DNS pointing your domain to this hostname. Example: streaming.aurorastream.com → this value."
  value       = aws_lb.main.dns_name
}

output "alb_zone_id" {
  description = "ALB hosted zone ID. Required for creating an Alias record in Route 53 (instead of a CNAME)."
  value       = aws_lb.main.zone_id
}

output "alb_arn" {
  description = "ALB ARN. Reference this in WAF associations (Phase 5)."
  value       = aws_lb.main.arn
}

output "target_group_arn" {
  description = "ALB Target Group ARN for the monolith. Used by CodeDeploy and ASG."
  value       = aws_lb_target_group.app.arn
}

# =============================================================================
# KMS
# =============================================================================

output "kms_key_arn" {
  description = "ARN of the project KMS Customer Managed Key (CMK). GDPR Art.32 — used to encrypt Aurora, ElastiCache, S3, and CloudWatch Logs."
  value       = aws_kms_key.main.arn
}

output "kms_key_id" {
  description = "Key ID of the project CMK. Use this when configuring additional services to use the same key."
  value       = aws_kms_key.main.key_id
}

output "kms_key_alias" {
  description = "Friendly alias for the CMK. Visible in the KMS console and CloudTrail audit logs."
  value       = aws_kms_alias.main.name
}

# =============================================================================
# RDS Aurora PostgreSQL
# =============================================================================

output "aurora_cluster_id" {
  description = "Aurora cluster identifier. Use in the AWS CLI or console: aws rds describe-db-clusters --db-cluster-identifier <this value>"
  value       = aws_rds_cluster.aurora.cluster_identifier
}

output "aurora_cluster_endpoint" {
  description = "Aurora WRITER endpoint. Use this as the primary database hostname in the Java app's JDBC connection string. All writes go here."
  value       = aws_rds_cluster.aurora.endpoint
  sensitive   = false  # Hostname only — not a secret. Password is in Secrets Manager.
}

output "aurora_reader_endpoint" {
  description = "Aurora READER endpoint. Route read-only queries here for better performance. Points to reader instances across AZs."
  value       = aws_rds_cluster.aurora.reader_endpoint
}

output "aurora_port" {
  description = "Aurora PostgreSQL port (5432). Use with aurora_cluster_endpoint to form the connection string."
  value       = aws_rds_cluster.aurora.port
}

output "aurora_database_name" {
  description = "Name of the default database in Aurora. Use in the JDBC URL: jdbc:postgresql://<endpoint>:<port>/<database_name>"
  value       = aws_rds_cluster.aurora.database_name
}

output "aurora_master_user_secret_arn" {
  description = "ARN of the Secrets Manager secret storing the Aurora master password. Retrieve with: aws secretsmanager get-secret-value --secret-id <this ARN>"
  value       = aws_rds_cluster.aurora.master_user_secret[0].secret_arn
  sensitive   = false  # ARN only — not the secret itself
}

# =============================================================================
# ElastiCache Redis
# =============================================================================

output "redis_primary_endpoint" {
  description = "ElastiCache Redis primary endpoint (for write operations). Use as the Redis connection host in the Java app."
  value       = aws_elasticache_replication_group.redis.primary_endpoint_address
}

output "redis_reader_endpoint" {
  description = "ElastiCache Redis reader endpoint (for read operations). Some Redis clients support read-from-replica automatically."
  value       = aws_elasticache_replication_group.redis.reader_endpoint_address
}

output "redis_port" {
  description = "Redis port (6379). Use with redis_primary_endpoint to form the connection string."
  value       = aws_elasticache_replication_group.redis.port
}

# =============================================================================
# S3
# =============================================================================

output "artifacts_bucket_name" {
  description = "Name of the S3 bucket storing CodePipeline artifacts and build outputs."
  value       = aws_s3_bucket.artifacts.bucket
}

output "logs_bucket_name" {
  description = "Name of the S3 bucket storing ALB access logs and application log archives."
  value       = aws_s3_bucket.logs.bucket
}

# =============================================================================
# CI/CD
# =============================================================================

output "codepipeline_name" {
  description = "CodePipeline name. Visible in the AWS CodePipeline console. Monitor pipeline executions here."
  value       = aws_codepipeline.monolith.name
}

output "codebuild_project_name" {
  description = "CodeBuild project name. View build logs and build history in the AWS CodeBuild console."
  value       = aws_codebuild_project.monolith.name
}

output "ecr_repository_url" {
  description = "ECR repository URL. Phase 2+: push Docker images here from CodeBuild. Format: <account>.dkr.ecr.<region>.amazonaws.com/<name>"
  value       = aws_ecr_repository.app.repository_url
}

# =============================================================================
# Observability
# =============================================================================

output "cloudwatch_dashboard_url" {
  description = "Direct URL to the Phase 1 CloudWatch dashboard. Bookmark this — it is the single pane of glass for Phase 1 health."
  value       = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards:name=${aws_cloudwatch_dashboard.main.dashboard_name}"
}

output "sns_alerts_topic_arn" {
  description = "SNS topic ARN for CloudWatch alarm notifications. Add email/PagerDuty/Slack subscriptions in the console."
  value       = aws_sns_topic.alerts.arn
}

output "app_log_group_name" {
  description = "CloudWatch Logs log group for application logs. Use aws logs tail <this value> to follow live logs."
  value       = aws_cloudwatch_log_group.app.name
}

# =============================================================================
# IAM
# =============================================================================

output "ec2_instance_profile_name" {
  description = "IAM instance profile name for EC2 instances. Use this if you launch additional EC2 instances manually."
  value       = aws_iam_instance_profile.ec2_instance.name
}

output "ec2_instance_role_arn" {
  description = "IAM role ARN for EC2 instances. Referenced in the launch template."
  value       = aws_iam_role.ec2_instance.arn
}

# =============================================================================
# Useful composite outputs for application configuration
# =============================================================================

output "app_config_summary" {
  description = "Summary of connection endpoints for application configuration. Use these values to update the Java app's application.properties / application.yml."
  value = {
    db_writer_endpoint  = aws_rds_cluster.aurora.endpoint
    db_reader_endpoint  = aws_rds_cluster.aurora.reader_endpoint
    db_port             = aws_rds_cluster.aurora.port
    db_name             = aws_rds_cluster.aurora.database_name
    db_password_secret  = aws_rds_cluster.aurora.master_user_secret[0].secret_arn
    redis_host          = aws_elasticache_replication_group.redis.primary_endpoint_address
    redis_port          = aws_elasticache_replication_group.redis.port
    alb_dns             = aws_lb.main.dns_name
    region              = var.aws_region
  }
  sensitive = false  # Endpoints and ports are not sensitive — passwords are in Secrets Manager
}
