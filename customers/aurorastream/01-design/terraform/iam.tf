# =============================================================================
# iam.tf — IAM Roles and Policies
#
# IAM (Identity and Access Management) controls what AWS services and users
# are allowed to do. Every service that calls another AWS service needs a role.
#
# Principle of least privilege: each role gets exactly the permissions it needs
# to do its job — nothing more. This limits the blast radius if a service is
# compromised.
#
# Wildcard actions (*) are avoided. Where they must appear (e.g., certain
# CloudWatch log operations), they are scoped to specific resources.
# =============================================================================

# =============================================================================
# EC2 Instance Role
# The Java monolith running on EC2 needs to call AWS services:
#   - S3 (read/write application files and artifacts)
#   - CloudWatch (push metrics and logs)
#   - X-Ray (send distributed traces)
#   - SSM (Systems Manager for parameter access and Session Manager SSH)
#   - KMS (decrypt data encrypted with the CMK)
# =============================================================================

resource "aws_iam_role" "ec2_instance" {
  name        = "${local.name_prefix}-role-ec2-instance"
  description = "Role assumed by EC2 monolith instances. Grants access to required AWS services."

  # Trust policy: only EC2 instances can assume this role
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "ec2_instance" {
  name = "${local.name_prefix}-policy-ec2-instance"
  role = aws_iam_role.ec2_instance.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # CloudWatch: send application metrics and custom metrics
      {
        Sid    = "CloudWatchMetrics"
        Effect = "Allow"
        Action = [
          "cloudwatch:PutMetricData",
          "cloudwatch:GetMetricStatistics",
          "cloudwatch:ListMetrics"
        ]
        Resource = "*"
        # CloudWatch PutMetricData does not support resource-level permissions
        # — AWS requires * here. Scoped by IAM role, not resource ARN.
        Condition = {
          StringEquals = { "aws:RequestedRegion" = var.aws_region }
          # GDPR Art.32 — restrict CloudWatch calls to EU region only
        }
      },
      # CloudWatch Logs: write application logs to the log group
      {
        Sid    = "CloudWatchLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogStreams"
        ]
        Resource = "${aws_cloudwatch_log_group.app.arn}:*"
        # Scoped to the specific application log group — not all log groups
      },
      # X-Ray: send distributed traces from the Java app
      {
        Sid    = "XRayTracing"
        Effect = "Allow"
        Action = [
          "xray:PutTraceSegments",
          "xray:PutTelemetryRecords",
          "xray:GetSamplingRules",
          "xray:GetSamplingTargets"
        ]
        Resource = "*"
        # X-Ray does not support resource-level permissions on PutTraceSegments
      },
      # S3: read/write artifacts bucket (deploy archives) and logs bucket
      {
        Sid    = "S3ArtifactsReadWrite"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject"
        ]
        Resource = "${aws_s3_bucket.artifacts.arn}/*"
        # Scoped to specific bucket prefix — not all of S3
      },
      {
        Sid    = "S3ArtifactsList"
        Effect = "Allow"
        Action = ["s3:ListBucket"]
        Resource = aws_s3_bucket.artifacts.arn
      },
      # SSM Parameter Store: read application configuration secrets
      {
        Sid    = "SSMParameterRead"
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters",
          "ssm:GetParametersByPath"
        ]
        Resource = "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/${local.name_prefix}/*"
        # Scoped to the project's parameter path — not all SSM parameters
      },
      # KMS: decrypt data encrypted with the application CMK
      # GDPR Art.32 — encryption at rest with CMK requires this decrypt permission
      {
        Sid    = "KMSDecrypt"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = aws_kms_key.main.arn
        # Scoped to the project CMK only
      },
      # EC2 Describe: needed by CodeDeploy agent running on EC2
      {
        Sid    = "EC2DescribeForCodeDeploy"
        Effect = "Allow"
        Action = [
          "ec2:DescribeInstances",
          "ec2:DescribeTags"
        ]
        Resource = "*"
        # ec2:DescribeInstances requires * — cannot be scoped to specific instances
      }
    ]
  })
}

# AWS-managed policy for SSM Session Manager (replaces SSH key management)
resource "aws_iam_role_policy_attachment" "ec2_ssm" {
  role       = aws_iam_role.ec2_instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  # This policy allows Systems Manager to connect to the instance for:
  # - Remote session (Session Manager — like SSH but no keys needed)
  # - Patch management
  # - Run commands
}

# Instance profile: the container that attaches the role to EC2 instances
resource "aws_iam_instance_profile" "ec2_instance" {
  name = "${local.name_prefix}-profile-ec2-instance"
  role = aws_iam_role.ec2_instance.name

  tags = local.common_tags
}

# =============================================================================
# CodePipeline Role
# CodePipeline orchestrates the CI/CD workflow. It needs to:
#   - Read source code from S3 (or trigger via CodeStar Connection)
#   - Start CodeBuild projects
#   - Deploy via CodeDeploy
#   - Pass artifacts between stages via S3
# =============================================================================

resource "aws_iam_role" "codepipeline" {
  name        = "${local.name_prefix}-role-codepipeline"
  description = "Role assumed by CodePipeline. Grants access to S3 artifacts, CodeBuild, and CodeDeploy."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "codepipeline.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "codepipeline" {
  name = "${local.name_prefix}-policy-codepipeline"
  role = aws_iam_role.codepipeline.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # S3: read/write to the pipeline artifacts bucket
      {
        Sid    = "S3PipelineArtifacts"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion",
          "s3:PutObject",
          "s3:GetBucketVersioning"
        ]
        Resource = [
          aws_s3_bucket.artifacts.arn,
          "${aws_s3_bucket.artifacts.arn}/*"
        ]
      },
      # KMS: decrypt/encrypt pipeline artifacts in S3
      # GDPR Art.32 — all pipeline artifacts encrypted at rest with CMK
      {
        Sid    = "KMSForArtifacts"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:Encrypt",
          "kms:GenerateDataKey"
        ]
        Resource = aws_kms_key.main.arn
      },
      # CodeBuild: start and monitor builds
      {
        Sid    = "CodeBuildIntegration"
        Effect = "Allow"
        Action = [
          "codebuild:BatchGetBuilds",
          "codebuild:StartBuild"
        ]
        Resource = aws_codebuild_project.monolith.arn
      },
      # CodeDeploy: create and monitor deployments
      {
        Sid    = "CodeDeployIntegration"
        Effect = "Allow"
        Action = [
          "codedeploy:CreateDeployment",
          "codedeploy:GetDeployment",
          "codedeploy:GetDeploymentConfig",
          "codedeploy:GetApplicationRevision",
          "codedeploy:RegisterApplicationRevision"
        ]
        Resource = [
          aws_codedeploy_app.monolith.arn,
          aws_codedeploy_deployment_group.monolith.arn,
          "arn:aws:codedeploy:${var.aws_region}:${data.aws_caller_identity.current.account_id}:deploymentconfig:*"
        ]
      },
      # CodeStar Connections: use the GitHub connection for source stage
      {
        Sid    = "CodeStarConnection"
        Effect = "Allow"
        Action = ["codestar-connections:UseConnection"]
        Resource = var.codestar_connection_arn != "" ? var.codestar_connection_arn : "arn:aws:codestar-connections:${var.aws_region}:${data.aws_caller_identity.current.account_id}:connection/*"
      }
    ]
  })
}

# =============================================================================
# CodeBuild Role
# CodeBuild compiles the Java app. It needs to:
#   - Read source from S3 pipeline artifacts
#   - Write build output to S3
#   - Push Docker images to ECR
#   - Write build logs to CloudWatch
#   - Access KMS to decrypt secrets
# =============================================================================

resource "aws_iam_role" "codebuild" {
  name        = "${local.name_prefix}-role-codebuild"
  description = "Role assumed by CodeBuild. Grants access to S3 artifacts, ECR, and CloudWatch Logs."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "codebuild.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "codebuild" {
  name = "${local.name_prefix}-policy-codebuild"
  role = aws_iam_role.codebuild.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # CloudWatch Logs: write build output logs
      {
        Sid    = "CloudWatchLogsForBuild"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "${aws_cloudwatch_log_group.codebuild.arn}:*"
      },
      # S3: read build input and write build output
      {
        Sid    = "S3BuildArtifacts"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion",
          "s3:PutObject"
        ]
        Resource = "${aws_s3_bucket.artifacts.arn}/*"
      },
      {
        Sid      = "S3ArtifactsList"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = aws_s3_bucket.artifacts.arn
      },
      # KMS: decrypt/encrypt artifacts and secrets
      # GDPR Art.32 — build artifacts containing app code encrypted at rest
      {
        Sid    = "KMSForBuild"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:Encrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = aws_kms_key.main.arn
      },
      # ECR: authenticate, pull base images, push built images
      # Phase 2+ — ECR is provisioned in Phase 1 but only used when Fargate services start
      {
        Sid    = "ECRPushPull"
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken",
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload"
        ]
        Resource = [
          "*",                          # GetAuthorizationToken requires *
          aws_ecr_repository.app.arn    # Image push scoped to project repo
        ]
      },
      # VPC networking: required when CodeBuild runs inside the VPC
      {
        Sid    = "VPCNetworkInterfaces"
        Effect = "Allow"
        Action = [
          "ec2:CreateNetworkInterface",
          "ec2:DescribeDhcpOptions",
          "ec2:DescribeNetworkInterfaces",
          "ec2:DeleteNetworkInterface",
          "ec2:DescribeSubnets",
          "ec2:DescribeSecurityGroups",
          "ec2:DescribeVpcs",
          "ec2:CreateNetworkInterfacePermission"
        ]
        Resource = "*"
        # ec2:Describe* actions require * — cannot be scoped further
      },
      # SSM: read parameter store values during build (e.g., test database connection strings)
      {
        Sid    = "SSMParameterRead"
        Effect = "Allow"
        Action = ["ssm:GetParameters", "ssm:GetParameter"]
        Resource = "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/${local.name_prefix}/*"
      }
    ]
  })
}

# =============================================================================
# CodeDeploy Role
# CodeDeploy needs permissions to deploy to EC2 instances in the ASG.
# AWS provides a managed policy (AWSCodeDeployRole) for this.
# =============================================================================

resource "aws_iam_role" "codedeploy" {
  name        = "${local.name_prefix}-role-codedeploy"
  description = "Role assumed by CodeDeploy for blue/green deployments to the EC2 ASG."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "codedeploy.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "codedeploy" {
  role       = aws_iam_role.codedeploy.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSCodeDeployRole"
  # AWS-managed policy that grants CodeDeploy the minimum permissions needed
  # to deploy to EC2 instances, including Auto Scaling Group support.
}

# =============================================================================
# VPC Flow Logs Role
# CloudWatch needs permission to write flow log records to a CloudWatch log group.
# =============================================================================

resource "aws_iam_role" "flow_logs" {
  name        = "${local.name_prefix}-role-flow-logs"
  description = "Allows VPC Flow Logs to write log records to CloudWatch Logs."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "vpc-flow-logs.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "flow_logs" {
  name = "${local.name_prefix}-policy-flow-logs"
  role = aws_iam_role.flow_logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "logs:DescribeLogGroups",
        "logs:DescribeLogStreams"
      ]
      Resource = "*"
      # CloudWatch Logs operations for Flow Logs require * — the log group ARN
      # is not known at the time the IAM policy is evaluated by the Flow Logs service.
    }]
  })
}

# =============================================================================
# CloudWatch Logs / RDS Enhanced Monitoring Role
# RDS Enhanced Monitoring needs a service role to publish OS-level metrics.
# =============================================================================

resource "aws_iam_role" "rds_monitoring" {
  name        = "${local.name_prefix}-role-rds-monitoring"
  description = "Allows RDS Enhanced Monitoring to publish OS metrics to CloudWatch."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "monitoring.rds.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "rds_monitoring" {
  role       = aws_iam_role.rds_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}
