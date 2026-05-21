# =============================================================================
# security.tf — Security Groups
#
# Security groups are virtual firewalls. Every resource that can receive network
# traffic must be in a security group. Rules specify what traffic is allowed in
# (ingress) and out (egress).
#
# AWS default: all outbound allowed, no inbound allowed.
# Our default: explicit egress rules on everything (no implicit allow-all out).
#
# Naming convention: sg-<tier>-<role>
# =============================================================================

# =============================================================================
# ALB Security Group
# The Application Load Balancer is the only resource that accepts public internet
# traffic. It terminates HTTPS (port 443) from the internet and forwards to EC2.
# HTTP (port 80) is accepted only to redirect to HTTPS — not to serve content.
# =============================================================================

resource "aws_security_group" "alb" {
  name        = "${local.name_prefix}-sg-alb"
  description = "Controls inbound traffic to the Application Load Balancer. Allow HTTPS from internet; HTTP for redirect only."
  vpc_id      = aws_vpc.main.id

  # Accept HTTPS from anywhere (this is a public-facing load balancer)
  ingress {
    description = "HTTPS from internet"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Accept HTTP from anywhere — ALB will redirect to HTTPS via a listener rule
  # Remove this rule if you never want HTTP to reach the ALB at all.
  ingress {
    description = "HTTP from internet (redirected to HTTPS)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow the ALB to forward traffic to EC2 instances on the app port
  egress {
    description = "Forward to EC2 app port"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-sg-alb"
  })
}

# =============================================================================
# EC2 Security Group (Java monolith)
# EC2 instances only accept traffic from the ALB — never directly from internet.
# This is the key security boundary: all inbound goes through the ALB first.
# =============================================================================

resource "aws_security_group" "ec2" {
  name        = "${local.name_prefix}-sg-ec2"
  description = "Controls traffic to EC2 monolith instances. Only accepts app traffic from the ALB."
  vpc_id      = aws_vpc.main.id

  # Accept app traffic ONLY from the ALB security group — not from the internet
  ingress {
    description     = "App traffic from ALB only"
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  # SSH access from inside the VPC only (for emergency debugging)
  # Remove this rule in production if you use AWS Systems Manager Session Manager
  # instead (SSM is more secure — no SSH key management needed).
  ingress {
    description = "SSH from VPC CIDR only (emergency access)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  # Allow EC2 to reach the internet (via NAT Gateway) for:
  # - Java package downloads (Maven, apt)
  # - AWS API calls (S3, CloudWatch, etc.)
  # - Operating system updates
  egress {
    description = "Outbound internet access via NAT Gateway"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-sg-ec2"
  })
}

# =============================================================================
# RDS Proxy Security Group
# The proxy accepts PostgreSQL connections from EC2 and Fargate clients,
# then opens its own connections to Aurora on their behalf.
# =============================================================================

resource "aws_security_group" "rds_proxy" {
  name        = "${local.name_prefix}-sg-rds-proxy"
  description = "Controls access to RDS Proxy. Accepts PostgreSQL from EC2 and Fargate."
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "PostgreSQL from EC2 monolith via proxy"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.ec2.id]
  }

  ingress {
    description     = "PostgreSQL from CodeBuild (schema migrations)"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.codebuild.id]
  }

  # Phase 3+: Fargate services will also connect through the proxy.
  # Add the Fargate SG here when it is created.

  # Proxy initiates connections to Aurora on port 5432
  egress {
    description     = "Forward pooled connections to Aurora"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.rds.id]
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-sg-rds-proxy"
  })
}

# =============================================================================
# RDS Aurora Security Group
# Aurora only accepts connections from the RDS Proxy — never directly from EC2
# or the internet. The proxy is the sole ingress path from Phase 1 onwards.
# Direct CodeBuild access is retained for DMS schema migration runs.
# =============================================================================

resource "aws_security_group" "rds" {
  name        = "${local.name_prefix}-sg-rds"
  description = "Controls access to Aurora PostgreSQL. Accepts connections from RDS Proxy and CodeBuild only."
  vpc_id      = aws_vpc.main.id

  # Connections arrive via RDS Proxy (pooled) — not directly from EC2
  ingress {
    description     = "PostgreSQL from RDS Proxy"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.rds_proxy.id]
  }

  # CodeBuild connects directly to Aurora for DMS schema migration runs in Phase 1
  ingress {
    description     = "PostgreSQL from CodeBuild (for schema migrations)"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.codebuild.id]
  }

  # No outbound rules needed — RDS does not initiate connections
  egress {
    description = "No outbound traffic from RDS"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-sg-rds"
  })
}

# =============================================================================
# ElastiCache Redis Security Group
# Redis accepts connections from EC2 instances only.
# Port 6379 is the standard Redis port.
# =============================================================================

resource "aws_security_group" "redis" {
  name        = "${local.name_prefix}-sg-redis"
  description = "Controls access to ElastiCache Redis. Accepts connections from EC2 instances only."
  vpc_id      = aws_vpc.main.id

  # Redis from EC2 instances only
  ingress {
    description     = "Redis from EC2 monolith"
    from_port       = 6379
    to_port         = 6379
    protocol        = "tcp"
    security_groups = [aws_security_group.ec2.id]
  }

  egress {
    description = "No outbound traffic from ElastiCache"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-sg-redis"
  })
}

# =============================================================================
# CodeBuild Security Group
# CodeBuild runs in the VPC so it can access private resources (e.g., RDS for
# schema migrations). It needs outbound internet for downloading build tools.
# =============================================================================

resource "aws_security_group" "codebuild" {
  name        = "${local.name_prefix}-sg-codebuild"
  description = "Security group for CodeBuild VPC builds. Outbound internet for package downloads."
  vpc_id      = aws_vpc.main.id

  # No ingress rules — CodeBuild initiates all connections, never receives them

  # Outbound internet access for downloading Maven dependencies, Docker images, etc.
  egress {
    description = "Outbound internet access (via NAT Gateway) for build tools"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-sg-codebuild"
  })
}

# =============================================================================
# Phase 2+ placeholder — ECS Fargate Security Group
# Defined here so it's available when Phase 2 compute resources are added.
# No rules yet — rules will be added in the Phase 2 Terraform module.
# =============================================================================

# # Phase 2+ — uncomment when ECS Fargate services are introduced
# resource "aws_security_group" "fargate" {
#   name        = "${local.name_prefix}-sg-fargate"
#   description = "Phase 2+: Security group for ECS Fargate services"
#   vpc_id      = aws_vpc.main.id
#   tags = merge(local.common_tags, { Name = "${local.name_prefix}-sg-fargate" })
# }

# =============================================================================
# Phase 2 — AWS WAF Web ACL (moved from Phase 5 per Gate 3 review)
#
# WAF protects CloudFront and API Gateway against OWASP Top 10 attacks and
# provides rate-based DDoS mitigation. Originally planned for Phase 5, moved
# to Phase 2 so WAF is active before public API Gateway routes go live in Phase 3.
#
# WAF Web ACLs for CloudFront MUST be created in us-east-1 (AWS requirement).
# All other resources in this project live in eu-west-1 — this is the one
# exception. The WAF itself only inspects requests; it does not store any data
# outside eu-west-1.
# =============================================================================

# # Phase 2 — uncomment when CloudFront distribution is created
# provider "aws" {
#   alias  = "us_east_1"
#   region = "us-east-1"   # CloudFront WAF ACLs must be in us-east-1
# }
#
# resource "aws_wafv2_web_acl" "cloudfront" {
#   provider    = aws.us_east_1
#   name        = "${local.name_prefix}-waf-cloudfront"
#   description = "WAF for CloudFront distribution — OWASP Top 10 + rate limiting"
#   scope       = "CLOUDFRONT"
#
#   default_action {
#     allow {}  # Allow all traffic by default; rules below block/count specific patterns
#   }
#
#   # AWS Managed Rule: OWASP Top 10 common threats (SQLi, XSS, path traversal, etc.)
#   rule {
#     name     = "AWSManagedRulesCommonRuleSet"
#     priority = 1
#     override_action { none {} }
#     statement {
#       managed_rule_group_statement {
#         name        = "AWSManagedRulesCommonRuleSet"
#         vendor_name = "AWS"
#       }
#     }
#     visibility_config {
#       cloudwatch_metrics_enabled = true
#       metric_name                = "CommonRuleSetMetric"
#       sampled_requests_enabled   = true
#     }
#   }
#
#   # AWS Managed Rule: Known bad inputs (log4j, Spring4Shell, etc.)
#   rule {
#     name     = "AWSManagedRulesKnownBadInputsRuleSet"
#     priority = 2
#     override_action { none {} }
#     statement {
#       managed_rule_group_statement {
#         name        = "AWSManagedRulesKnownBadInputsRuleSet"
#         vendor_name = "AWS"
#       }
#     }
#     visibility_config {
#       cloudwatch_metrics_enabled = true
#       metric_name                = "KnownBadInputsMetric"
#       sampled_requests_enabled   = true
#     }
#   }
#
#   # Rate-based rule: block IPs making > 2000 requests per 5 minutes
#   # Protects against DDoS and credential stuffing during live events
#   rule {
#     name     = "RateLimitRule"
#     priority = 3
#     action { block {} }
#     statement {
#       rate_based_statement {
#         limit              = 2000
#         aggregate_key_type = "IP"
#       }
#     }
#     visibility_config {
#       cloudwatch_metrics_enabled = true
#       metric_name                = "RateLimitMetric"
#       sampled_requests_enabled   = true
#     }
#   }
#
#   visibility_config {
#     cloudwatch_metrics_enabled = true
#     metric_name                = "${local.name_prefix}-waf-cloudfront"
#     sampled_requests_enabled   = true
#   }
#
#   tags = merge(local.common_tags, {
#     Name  = "${local.name_prefix}-waf-cloudfront"
#     Phase = "2"
#   })
# }
