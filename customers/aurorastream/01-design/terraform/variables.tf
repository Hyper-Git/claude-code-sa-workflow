# =============================================================================
# variables.tf — AuroraStream Phase 1 Foundation
# All input variables with types, descriptions, and safe defaults.
# Every variable gets a description so the team knows what it controls.
# =============================================================================

# -----------------------------------------------------------------------------
# Core project identity
# These are the two values woven into every resource name and tag.
# Change them once here and everything inherits the new value.
# -----------------------------------------------------------------------------

variable "project" {
  type        = string
  description = "Short project name used in resource naming and tags. Lowercase letters and hyphens only."
  default     = "aurorastream"
}

variable "environment" {
  type        = string
  description = "Deployment environment: dev, staging, or prod. Controls resource sizing and retention settings."
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

# -----------------------------------------------------------------------------
# AWS region
# MUST remain eu-west-1 (Ireland) for GDPR data residency compliance.
# Ravi Patel (CISO) has a hard requirement: no customer data outside the EU.
# Changing this variable to a non-EU region violates that requirement.
# -----------------------------------------------------------------------------

variable "aws_region" {
  type        = string
  description = "AWS deployment region. MUST be an EU region for GDPR compliance. Default: eu-west-1 (Ireland)."
  default     = "eu-west-1"
}

# -----------------------------------------------------------------------------
# Networking
# -----------------------------------------------------------------------------

variable "vpc_cidr" {
  type        = string
  description = "CIDR block for the VPC. Default /16 gives 65,536 addresses across all subnet tiers."
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  type        = list(string)
  description = "One CIDR per public subnet (one per AZ). Public subnets host the ALB and NAT Gateways."
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  type        = list(string)
  description = "One CIDR per private subnet (one per AZ). EC2 monolith instances live here — no direct internet access."
  default     = ["10.0.10.0/24", "10.0.11.0/24"]
}

variable "data_subnet_cidrs" {
  type        = list(string)
  description = "One CIDR per data subnet (one per AZ). RDS Aurora and ElastiCache live here — isolated from compute tier."
  default     = ["10.0.20.0/24", "10.0.21.0/24"]
}

# -----------------------------------------------------------------------------
# EC2 monolith
# r6i family provides the memory-to-CPU ratio Java apps need (large heap sizes).
# r6i.large is the minimum for a Java monolith — revisit after Phase 1 metrics.
# -----------------------------------------------------------------------------

variable "ec2_instance_type" {
  type        = string
  description = "EC2 instance type for the Java monolith ASG. r6i.large recommended as starting point — right-size after 30 days of CloudWatch metrics."
  default     = "r6i.large"
}

variable "ec2_ami_id" {
  type        = string
  description = "AMI ID for EC2 instances. Must be Amazon Linux 2023 (AWS-managed, patched). Find latest: aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

variable "asg_min_size" {
  type        = number
  description = "Minimum number of EC2 instances in the Auto Scaling Group. 1 for dev, 2 for prod."
  default     = 1
}

variable "asg_max_size" {
  type        = number
  description = "Maximum number of EC2 instances. Set an explicit ceiling to prevent runaway scaling costs (Elena's requirement)."
  default     = 4
}

variable "asg_desired_capacity" {
  type        = number
  description = "Desired number of EC2 instances at steady state. Matches min for dev, match prod baseline after Phase 1 metrics."
  default     = 1
}

variable "key_pair_name" {
  type        = string
  description = "EC2 Key Pair name for SSH emergency access. Create this manually first: aws ec2 create-key-pair. Leave empty to disable SSH."
  default     = ""
}

# -----------------------------------------------------------------------------
# RDS Aurora PostgreSQL
# Aurora is schema-compatible with standard PostgreSQL — the existing app
# should connect without code changes, just a new connection string.
# -----------------------------------------------------------------------------

variable "aurora_instance_class" {
  type        = string
  description = "Aurora PostgreSQL instance class. db.r6g.xlarge (4 vCPU, 32 GB) sized for confirmed 600 GB dataset at 1,200 req/sec peak monolith load with RDS Proxy pooling. Right-size after 30 days of Performance Insights."
  default     = "db.r6g.xlarge"
}

variable "aurora_engine_version" {
  type        = string
  description = "Aurora PostgreSQL engine version. 15.x is current LTS. Must match the PostgreSQL version the existing app uses."
  default     = "15.4"
}

variable "aurora_db_name" {
  type        = string
  description = "Name of the default database created in Aurora. Match the existing PostgreSQL database name to minimise connection string changes."
  default     = "aurorastream"
}

variable "aurora_master_username" {
  type        = string
  description = "Master username for Aurora. Do not use 'admin' or 'root' — too guessable. Store the password in Secrets Manager, not here."
  default     = "auroraadmin"
}

variable "aurora_backup_retention_days" {
  type        = number
  description = "Days to retain automated Aurora backups. 7 minimum for GDPR compliance; increase to 30 if longer audit windows are required."
  default     = 7
}

# -----------------------------------------------------------------------------
# ElastiCache for Redis
# Phase 1: provisioned cluster (simple, predictable cost)
# Phase 4: consider ElastiCache Serverless for variable live-event load
# -----------------------------------------------------------------------------

variable "redis_node_type" {
  type        = string
  description = "ElastiCache Redis node type. cache.r6g.2xlarge (52 GB) required for the confirmed 40 GB Redis dataset — each Multi-AZ node holds a full copy so per-node capacity must exceed total dataset size."
  default     = "cache.r6g.2xlarge"
}

variable "redis_engine_version" {
  type        = string
  description = "Redis engine version. Must match the version the existing self-managed Redis uses to ensure client compatibility."
  default     = "7.1"
}

variable "redis_num_cache_clusters" {
  type        = number
  description = "Number of cache nodes (1 = no replication; 2+ enables Multi-AZ replication). 2 for prod resilience."
  default     = 2
}

# -----------------------------------------------------------------------------
# S3 buckets
# One bucket is created per logical purpose so access policies can be scoped.
# The state bucket is NOT managed here — see GETTING_STARTED.md.
# -----------------------------------------------------------------------------

variable "artifacts_bucket_suffix" {
  type        = string
  description = "Suffix appended to the artifacts S3 bucket name. Must be globally unique (S3 bucket names are global). Use a random suffix or your account ID."
  default     = ""
}

# -----------------------------------------------------------------------------
# CodePipeline / CodeBuild
# Phase 1 CI/CD replaces manual deployments ("every deployment is a gamble").
# The source is a GitHub/GitLab repo connected via AWS CodeStar Connections.
# -----------------------------------------------------------------------------

variable "codestar_connection_arn" {
  type        = string
  description = "ARN of the AWS CodeStar Connection to GitHub/GitLab. Create this in the CodePipeline console first: Settings → Connections → Create connection. Then paste the ARN here."
  default     = ""
}

variable "repo_owner" {
  type        = string
  description = "GitHub organisation or user that owns the source repository."
  default     = "aurorastream"
}

variable "repo_name" {
  type        = string
  description = "Name of the source repository in GitHub."
  default     = "aurorastream-monolith"
}

variable "repo_branch" {
  type        = string
  description = "Git branch to trigger the pipeline. Typically 'main' for production, 'develop' for dev."
  default     = "main"
}

variable "build_compute_type" {
  type        = string
  description = "CodeBuild compute type. BUILD_GENERAL1_SMALL is sufficient for Maven builds on the Java monolith. Upgrade if build times exceed 10 minutes."
  default     = "BUILD_GENERAL1_SMALL"
}

variable "build_image" {
  type        = string
  description = "Docker image for CodeBuild build environment. aws/codebuild/standard:7.0 includes Java 17, Maven 3.9, Docker."
  default     = "aws/codebuild/standard:7.0"
}

# -----------------------------------------------------------------------------
# CloudWatch observability
# Retention and alerting thresholds — tune after 30 days of baseline metrics.
# -----------------------------------------------------------------------------

variable "log_retention_days" {
  type        = number
  description = "CloudWatch Logs retention period in days. 90 days minimum to satisfy audit/investigation needs. GDPR data minimisation (Art.5) — don't retain longer than necessary."
  default     = 90
}

variable "alarm_email" {
  type        = string
  description = "Email address to receive CloudWatch alarm notifications. Use a team alias, not a personal inbox."
  default     = ""
}

# -----------------------------------------------------------------------------
# KMS
# Single region CMK (eu-west-1). Single-region keys ensure encrypted data
# cannot be decrypted outside the EU — critical for GDPR Art.32.
# -----------------------------------------------------------------------------

variable "kms_deletion_window_days" {
  type        = number
  description = "Waiting period before KMS key deletion takes effect. 30 days minimum gives time to detect accidental deletion before data is permanently lost."
  default     = 30
}

# -----------------------------------------------------------------------------
# Terraform state backend
# These values must match the manually-created resources in GETTING_STARTED.md.
# They are defined here as variables so the backend block in main.tf can
# reference consistent values.
# -----------------------------------------------------------------------------

variable "tf_state_bucket" {
  type        = string
  description = "Name of the S3 bucket used to store Terraform remote state. Created manually before first 'terraform init' — see GETTING_STARTED.md."
  default     = "aurorastream-terraform-state"
}

variable "tf_state_lock_table" {
  type        = string
  description = "Name of the DynamoDB table used for Terraform state locking. Created manually before first 'terraform init' — see GETTING_STARTED.md."
  default     = "aurorastream-terraform-locks"
}

# -----------------------------------------------------------------------------
# ACM Certificate
# The ALB HTTPS listener requires an ACM certificate for your domain.
# Create or import the certificate in ACM (eu-west-1) before running
# terraform apply. See GETTING_STARTED.md Step 4 for instructions.
#
# If this variable is empty, the HTTPS listener is not created and the ALB
# will only serve HTTP (port 80 redirect). Set this before go-live.
# -----------------------------------------------------------------------------

variable "acm_certificate_arn" {
  type        = string
  description = "ARN of the ACM certificate for the ALB HTTPS listener. Must be issued or imported in eu-west-1. If empty, the HTTPS listener is skipped (HTTP only). See GETTING_STARTED.md Step 4."
  default     = ""
}
