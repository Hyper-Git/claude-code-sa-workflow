# =============================================================================
# data.tf — Stateful data layer: KMS, RDS Aurora PostgreSQL, ElastiCache Redis
#
# This file provisions the three components that store AuroraStream's data:
#   1. KMS Customer Managed Key — the encryption key for everything else
#   2. Aurora PostgreSQL — migrating from self-managed PostgreSQL
#   3. ElastiCache Redis — migrating from self-managed Redis
#
# ALL stateful resources use the KMS CMK for encryption at rest.
# This is Ravi Patel's explicit compliance requirement and mandatory under
# GDPR Art.32 (encryption of personal data at rest).
# =============================================================================

# =============================================================================
# KMS Customer Managed Key (CMK)
#
# A CMK is an encryption key you own and control — unlike AWS-managed keys,
# you can audit every use of this key via CloudTrail, rotate it on your schedule,
# and revoke access to it in an emergency.
#
# GDPR Art.32 — encryption at rest. Single-region key (eu-west-1) means
# encrypted data cannot be decrypted outside the EU, even if data bytes
# are somehow exfiltrated — they are meaningless without this key.
# =============================================================================

resource "aws_kms_key" "main" {
  description             = "AuroraStream Phase 1 CMK — encrypts Aurora, ElastiCache, S3, and CloudWatch Logs. GDPR Art.32."
  deletion_window_in_days = var.kms_deletion_window_days

  # Enable key rotation: AWS automatically creates a new key material every year.
  # Old data encrypted under previous key material remains decryptable —
  # no re-encryption of existing data needed.
  enable_key_rotation = true

  # Multi-region = false means this key only works in eu-west-1.
  # Encrypted data cannot be decrypted in any other region — GDPR Art.32.
  multi_region = false

  # Key policy: controls who can manage and use this key.
  # Without a key policy, nobody (not even root) can use the key.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # Statement 1: Account root can administer the key (required)
      # This prevents the key from being locked out of all access.
      {
        Sid    = "EnableRootAccountAccess"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      # Statement 2: EC2 instances can use the key to decrypt their data
      {
        Sid    = "EC2InstanceDecrypt"
        Effect = "Allow"
        Principal = {
          AWS = aws_iam_role.ec2_instance.arn
        }
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = "*"
      },
      # Statement 3: RDS can use the key to encrypt Aurora storage
      {
        Sid    = "RDSEncryption"
        Effect = "Allow"
        Principal = {
          Service = "rds.amazonaws.com"
        }
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:CreateGrant",
          "kms:DescribeKey"
        ]
        Resource = "*"
        Condition = {
          StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
        }
      },
      # Statement 4: ElastiCache can use the key for at-rest encryption
      {
        Sid    = "ElastiCacheEncryption"
        Effect = "Allow"
        Principal = {
          Service = "elasticache.amazonaws.com"
        }
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:CreateGrant",
          "kms:DescribeKey"
        ]
        Resource = "*"
        Condition = {
          StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
        }
      },
      # Statement 5: CloudWatch Logs can encrypt log data at rest
      {
        Sid    = "CloudWatchLogsEncryption"
        Effect = "Allow"
        Principal = {
          Service = "logs.${var.aws_region}.amazonaws.com"
        }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = "*"
        Condition = {
          ArnEquals = {
            "kms:EncryptionContext:aws:logs:arn" = "arn:aws:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:*"
          }
        }
      },
      # Statement 6: CodePipeline and CodeBuild can encrypt/decrypt artifacts
      {
        Sid    = "CICDPipelineArtifacts"
        Effect = "Allow"
        Principal = {
          AWS = [
            aws_iam_role.codepipeline.arn,
            aws_iam_role.codebuild.arn
          ]
        }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = "*"
      },
      # Statement 7: CloudWatch Alarms can publish to the KMS-encrypted SNS topic.
      # Without this grant, CloudWatch cannot call GenerateDataKey on the CMK when
      # publishing an alarm notification — alarm emails are silently dropped.
      {
        Sid    = "CloudWatchAlarmsToSNS"
        Effect = "Allow"
        Principal = {
          Service = "cloudwatch.amazonaws.com"
        }
        Action = [
          "kms:GenerateDataKey",
          "kms:Decrypt"
        ]
        Resource = "*"
        Condition = {
          StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
        }
      },
      # Statement 8: ELB log delivery service can generate data keys to write
      # access logs to the KMS-encrypted S3 logs bucket.
      # Without this grant, ALB access log delivery silently fails despite the
      # S3 bucket policy granting s3:PutObject to the ELB delivery account.
      {
        Sid    = "ELBAccessLogsKMS"
        Effect = "Allow"
        Principal = {
          Service = "logdelivery.elasticloadbalancing.amazonaws.com"
        }
        Action = [
          "kms:GenerateDataKey"
        ]
        Resource = "*"
        Condition = {
          StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
        }
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name        = "${local.name_prefix}-cmk"
    Description = "GDPR Art.32 — primary encryption key, eu-west-1 single-region"
  })
}

# Human-readable alias for the key (easier to find in the console and in logs)
resource "aws_kms_alias" "main" {
  name          = "alias/${local.name_prefix}-main"
  target_key_id = aws_kms_key.main.key_id
}

# =============================================================================
# S3 Buckets
# Two buckets: one for build/deployment artifacts, one for logs.
# Both encrypted with the CMK. Both block all public access.
# =============================================================================

# --- Artifacts Bucket ---
# Stores: CodePipeline artifacts, build outputs, deployment packages
resource "aws_s3_bucket" "artifacts" {
  bucket = local.artifacts_bucket_name

  # Prevent accidental deletion of the bucket and its contents
  force_destroy = false

  tags = merge(local.common_tags, {
    Name    = local.artifacts_bucket_name
    Purpose = "CodePipeline artifacts and deployment packages"
  })
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"           # GDPR Art.32 — encryption at rest
      kms_master_key_id = aws_kms_key.main.arn
    }
    bucket_key_enabled = true
    # bucket_key_enabled reduces KMS API calls (and cost) by caching the data key
  }
}

resource "aws_s3_bucket_versioning" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  versioning_configuration {
    status = "Enabled"
    # Versioning allows recovery of accidentally overwritten or deleted artifacts.
  }
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  # Block all forms of public access — artifacts must never be publicly readable
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  rule {
    id     = "delete-old-artifacts"
    status = "Enabled"
    # Delete artifacts older than 90 days — GDPR Art.5 data minimisation principle
    expiration {
      days = 90
    }
    # Delete non-current versions (from versioning) after 30 days
    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}

# --- Logs Bucket ---
# Stores: ALB access logs, S3 server access logs, application logs archive
resource "aws_s3_bucket" "logs" {
  bucket = local.logs_bucket_name

  force_destroy = false

  tags = merge(local.common_tags, {
    Name    = local.logs_bucket_name
    Purpose = "Centralised log storage — ALB access logs, application logs archive"
  })
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"           # GDPR Art.32 — log data encrypted at rest
      kms_master_key_id = aws_kms_key.main.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "logs" {
  bucket = aws_s3_bucket.logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    id     = "transition-and-expire-logs"
    status = "Enabled"

    # Move logs to cheaper storage after 30 days
    transition {
      days          = 30
      storage_class = "STANDARD_IA"
    }
    # Move to Glacier after 90 days (for long-term audit retention)
    transition {
      days          = 90
      storage_class = "GLACIER"
    }
    # Delete after 365 days — GDPR Art.5 data minimisation principle
    # Extend this if your compliance framework requires longer retention (e.g., PCI DSS = 12 months active + 12 months archive)
    expiration {
      days = 365
    }
  }
}

# Bucket policy for logs bucket — allow ELB/ALB to write access logs
resource "aws_s3_bucket_policy" "logs" {
  bucket = aws_s3_bucket.logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowELBAccessLogs"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::156460612806:root"
          # 156460612806 is the AWS-owned account for ELB access logs in eu-west-1.
          # This account ID is region-specific — see AWS docs for other regions.
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.logs.arn}/alb-logs/*"
      }
    ]
  })
}

# =============================================================================
# RDS Aurora PostgreSQL Cluster
#
# Aurora is schema-compatible with standard PostgreSQL — the Java monolith
# connects to it using the same JDBC driver and SQL queries it uses today.
# The only change required is the JDBC connection string (hostname + port).
#
# Phase 1: Single-region, Multi-AZ within eu-west-1
# Phase 4: Aurora Global Database will add eu-central-1 as DR secondary
# =============================================================================

# DB subnet group: tells Aurora which subnets it may place instances in.
# We use the "data" subnets — most isolated tier, no internet route.
resource "aws_db_subnet_group" "aurora" {
  name        = "${local.name_prefix}-aurora-subnet-group"
  description = "Subnet group for Aurora PostgreSQL — uses data tier subnets (most isolated)"
  subnet_ids  = aws_subnet.data[*].id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-aurora-subnet-group"
  })
}

# Aurora parameter group: overrides default PostgreSQL settings.
# We enable audit logging and slow query logging for Ravi's compliance requirements.
resource "aws_rds_cluster_parameter_group" "aurora" {
  name        = "${local.name_prefix}-aurora-pg-params"
  family      = "aurora-postgresql15"
  description = "AuroraStream Aurora PostgreSQL 15 cluster parameters — audit logging enabled"

  # Enable general query log — writes all SQL statements to CloudWatch Logs
  # Required for Ravi's audit visibility requirement ("no black-box services")
  parameter {
    name         = "log_statement"
    value        = "ddl"      # Log DDL (CREATE, ALTER, DROP) statements only in prod
    apply_method = "immediate" # Change takes effect immediately
  }

  # Log slow queries: any query taking longer than 1 second is flagged
  parameter {
    name         = "log_min_duration_statement"
    value        = "1000"     # milliseconds
    apply_method = "immediate"
  }

  # Log connections and disconnections (useful for security audit)
  parameter {
    name         = "log_connections"
    value        = "1"
    apply_method = "immediate"
  }

  parameter {
    name         = "log_disconnections"
    value        = "1"
    apply_method = "immediate"
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-aurora-params"
  })
}

# Aurora Cluster: the logical database cluster (manages failover between instances)
resource "aws_rds_cluster" "aurora" {
  cluster_identifier = "${local.name_prefix}-aurora"
  engine             = "aurora-postgresql"
  engine_version     = var.aurora_engine_version
  database_name      = var.aurora_db_name
  master_username    = var.aurora_master_username

  # IMPORTANT: Do NOT set master_password here in plain text.
  # Use manage_master_user_password = true so Aurora stores the password
  # in AWS Secrets Manager automatically. The app retrieves it via Secrets Manager.
  manage_master_user_password = true
  master_user_secret_kms_key_id = aws_kms_key.main.arn
  # GDPR Art.32 — database master password encrypted with CMK in Secrets Manager

  db_subnet_group_name            = aws_db_subnet_group.aurora.name
  vpc_security_group_ids          = [aws_security_group.rds.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.aurora.name

  # Backup and maintenance
  backup_retention_period   = var.aurora_backup_retention_days
  preferred_backup_window   = "03:00-04:00"    # 3-4 AM UTC (off-peak for EU)
  preferred_maintenance_window = "mon:04:00-mon:05:00"  # After backup window

  # Skip final snapshot is false in prod — ALWAYS create a snapshot before
  # terraform destroy so you can recover data
  skip_final_snapshot       = var.environment == "dev" ? true : false
  final_snapshot_identifier = "${local.name_prefix}-aurora-final-snapshot"

  # GDPR Art.32 — encryption at rest with CMK. This setting cannot be changed
  # after cluster creation — it must be set at creation time.
  storage_encrypted = true  # GDPR Art.32 — encryption at rest
  kms_key_id        = aws_kms_key.main.arn

  # Deletion protection: prevents accidental deletion via Terraform or console.
  # Set to false only when you intentionally want to delete the cluster.
  deletion_protection = var.environment == "prod" ? true : false

  # Enable CloudWatch Logs export for audit logs
  # These logs flow to CloudWatch Logs for Ravi's team to access
  enabled_cloudwatch_logs_exports = ["postgresql"]

  # Apply changes immediately (for non-prod). In prod, set to false to apply
  # during the next maintenance window.
  apply_immediately = var.environment != "prod"

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-aurora"
  })
}

# Aurora instances: the actual compute nodes in the cluster.
# Instance 1 = writer (primary), Instance 2 = reader in the second AZ.
# Aurora automatically fails over from writer to reader if the writer AZ fails.
resource "aws_rds_cluster_instance" "aurora" {
  count = local.az_count  # 2 instances: 1 writer + 1 reader

  identifier         = "${local.name_prefix}-aurora-${count.index + 1}"
  cluster_identifier = aws_rds_cluster.aurora.id
  instance_class     = var.aurora_instance_class
  engine             = aws_rds_cluster.aurora.engine
  engine_version     = aws_rds_cluster.aurora.engine_version

  # Enhanced monitoring: publishes OS-level metrics (CPU, memory, disk I/O)
  # every 60 seconds to CloudWatch. Useful for diagnosing database performance.
  monitoring_interval = 60
  monitoring_role_arn = aws_iam_role.rds_monitoring.arn

  # Enable Performance Insights: query-level performance analytics in the console.
  # Free for 7 days retention on Aurora instances.
  performance_insights_enabled          = true
  performance_insights_kms_key_id       = aws_kms_key.main.arn  # GDPR Art.32
  performance_insights_retention_period = 7

  # Distribute readers across AZs for HA
  availability_zone = data.aws_availability_zones.available.names[count.index]

  apply_immediately = var.environment != "prod"

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-aurora-${count.index + 1}"
    Role = count.index == 0 ? "writer" : "reader"
  })
}

# =============================================================================
# RDS Proxy — Phase 1 addition (moved from Phase 3 original plan)
#
# RDS Proxy sits between the Java monolith (and later Fargate services) and
# Aurora. It pools and multiplexes database connections, preventing Aurora
# connection exhaustion when both EC2 and Fargate services connect simultaneously
# during the Phase 3 dual-running period.
#
# Without RDS Proxy, Aurora db.r6g.2xlarge supports ~1,700 max connections.
# With 3 EC2 instances (each holding a JDBC connection pool of 100-200) plus
# growing Fargate tasks, exhaustion is a realistic Phase 3 risk.
# =============================================================================

resource "aws_iam_role" "rds_proxy" {
  name        = "${local.name_prefix}-role-rds-proxy"
  description = "Allows RDS Proxy to read Aurora credentials from Secrets Manager"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "rds.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "rds_proxy" {
  name = "${local.name_prefix}-policy-rds-proxy"
  role = aws_iam_role.rds_proxy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadAuroraSecret"
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Resource = aws_rds_cluster.aurora.master_user_secret[0].secret_arn
      },
      {
        Sid    = "DecryptWithCMK"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:DescribeKey"
        ]
        Resource = aws_kms_key.main.arn
      }
    ]
  })
}

resource "aws_db_proxy" "aurora" {
  name                   = "${local.name_prefix}-rds-proxy"
  debug_logging          = false
  engine_family          = "POSTGRESQL"
  idle_client_timeout    = 1800  # 30 minutes — close idle connections to reclaim pool slots
  require_tls            = true  # GDPR Art.32 — TLS required for all proxy connections
  role_arn               = aws_iam_role.rds_proxy.arn
  vpc_security_group_ids = [aws_security_group.rds_proxy.id]
  vpc_subnet_ids         = aws_subnet.data[*].id

  auth {
    auth_scheme = "SECRETS"
    description = "Aurora master credentials via Secrets Manager"
    iam_auth    = "REQUIRED"  # Enforce IAM authentication — no password-based proxy access
    secret_arn  = aws_rds_cluster.aurora.master_user_secret[0].secret_arn
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-rds-proxy"
  })
}

resource "aws_db_proxy_default_target_group" "aurora" {
  db_proxy_name = aws_db_proxy.aurora.name

  connection_pool_config {
    connection_borrow_timeout    = 120  # Seconds to wait for a pool slot before error
    max_connections_percent      = 80   # Proxy uses up to 80% of Aurora max_connections
    max_idle_connections_percent = 50   # Release idle connections after this % threshold
  }
}

resource "aws_db_proxy_target" "aurora" {
  db_cluster_identifier = aws_rds_cluster.aurora.cluster_identifier
  db_proxy_name         = aws_db_proxy.aurora.name
  target_group_name     = aws_db_proxy_default_target_group.aurora.name
}

# =============================================================================
# ElastiCache for Redis
#
# Migrating from self-managed Redis to AWS-managed ElastiCache.
# Phase 1: provisioned replication group with Multi-AZ (simple and predictable)
# Phase 4+: consider ElastiCache Serverless for variable live-event load
#
# The Java monolith connects using the same Redis client (Jedis, Lettuce, etc.)
# and same Redis commands — only the hostname changes.
# =============================================================================

# Subnet group: tells ElastiCache which subnets it may use.
# Same data tier subnets as Aurora — most isolated.
resource "aws_elasticache_subnet_group" "redis" {
  name        = "${local.name_prefix}-redis-subnet-group"
  description = "Subnet group for ElastiCache Redis — uses data tier subnets"
  subnet_ids  = aws_subnet.data[*].id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-redis-subnet-group"
  })
}

# Redis parameter group: configure Redis settings
resource "aws_elasticache_parameter_group" "redis" {
  family      = "redis7"
  name        = "${local.name_prefix}-redis-params"
  description = "AuroraStream Redis 7 parameters"

  # Enable lazy freeing for large dataset evictions (improves latency)
  parameter {
    name  = "lazyfree-lazy-eviction"
    value = "yes"
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-redis-params"
  })
}

# ElastiCache Replication Group (Redis cluster with Multi-AZ)
# "Replication group" in ElastiCache terms = Redis cluster with a primary
# and one or more read replicas, with automatic failover between AZs.
resource "aws_elasticache_replication_group" "redis" {
  replication_group_id = "${local.name_prefix}-redis"
  description          = "AuroraStream Redis cache — Phase 1 provisioned. Phase 4+ will evaluate ElastiCache Serverless."

  engine               = "redis"
  engine_version       = var.redis_engine_version
  node_type            = var.redis_node_type
  num_cache_clusters   = var.redis_num_cache_clusters   # 2 = primary + 1 replica, Multi-AZ

  subnet_group_name    = aws_elasticache_subnet_group.redis.name
  security_group_ids   = [aws_security_group.redis.id]
  parameter_group_name = aws_elasticache_parameter_group.redis.name

  port = 6379  # Standard Redis port

  # Multi-AZ: if the primary node fails, ElastiCache promotes the replica
  # to primary automatically (typically within 1-2 minutes)
  multi_az_enabled           = var.redis_num_cache_clusters > 1
  automatic_failover_enabled = var.redis_num_cache_clusters > 1

  # GDPR Art.32 — encrypt Redis data at rest with the project CMK
  at_rest_encryption_enabled = true   # GDPR Art.32 — encryption at rest
  kms_key_id                 = aws_kms_key.main.arn

  # TLS in transit: encrypt all communication between the app and Redis.
  # The Redis client must be configured to use TLS (most modern clients support this).
  transit_encryption_enabled = true   # GDPR Art.32 — encryption in transit

  # Maintenance and backup window
  maintenance_window       = "tue:03:00-tue:04:00"
  snapshot_window          = "02:00-03:00"
  snapshot_retention_limit = 7   # Keep 7 days of Redis snapshots

  # Notifications: send failover and maintenance events to SNS
  # notification_topic_arn = aws_sns_topic.alerts.arn  # Uncomment after creating SNS topic

  apply_immediately = var.environment != "prod"

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-redis"
  })
}
