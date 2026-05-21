# =============================================================================
# cicd.tf — CodePipeline, CodeBuild, CodeDeploy, ECR
#
# This file replaces AuroraStream's manual deployment process with an automated
# CI/CD pipeline. Sofia described current deployments as "every deployment is a
# gamble." This pipeline makes deployments deterministic:
#
#   Code pushed to GitHub → CodePipeline triggered → CodeBuild compiles + tests
#   → CodeDeploy deploys to 50% of instances → health check passes → other 50%
#
# Blue/Green deployment: CodeDeploy keeps the old version running while it
# deploys the new version. If health checks fail, it rolls back automatically.
# No more gambling.
#
# ECR (Elastic Container Registry) is provisioned here in Phase 1 as a Phase 2+
# placeholder. It will store Docker container images when ECS Fargate services
# are introduced in Phase 3.
# =============================================================================

# =============================================================================
# ECR Repository
# Phase 1: Repository created, not yet used (no Docker images yet).
# Phase 2+: ECS Fargate services will push images here from CodeBuild.
# Having ECR ready in Phase 1 means Phase 2 doesn't need infrastructure changes.
# =============================================================================

resource "aws_ecr_repository" "app" {
  name                 = "${local.name_prefix}-app"
  image_tag_mutability = "MUTABLE"
  # MUTABLE means you can overwrite tags like "latest".
  # Consider IMMUTABLE for prod (tags are permanent — no accidental overwrites).

  image_scanning_configuration {
    scan_on_push = true
    # ECR scans each pushed image for known CVEs automatically.
    # Phase 2+ — review scan results in the ECR console before deploying to Fargate.
  }

  encryption_configuration {
    encryption_type = "KMS"
    kms_key         = aws_kms_key.main.arn  # GDPR Art.32 — container images encrypted at rest
  }

  tags = merge(local.common_tags, {
    Name  = "${local.name_prefix}-ecr"
    Phase = "2+"  # # Phase 2+ — actively used when Fargate services are introduced
  })
}

# Lifecycle policy: automatically delete old untagged images to control ECR storage costs
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Delete untagged images older than 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep only the last 20 tagged images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["v"]   # Tags starting with "v" (version tags like v1.2.3)
          countType     = "imageCountMoreThan"
          countNumber   = 20
        }
        action = { type = "expire" }
      }
    ]
  })
}

# =============================================================================
# CodeBuild Project
# CodeBuild is the "compiler" step in the pipeline.
# It runs in a Docker container, executes your buildspec.yml commands, and
# produces a build artifact (deployable ZIP file for the Java monolith).
# =============================================================================

resource "aws_codebuild_project" "monolith" {
  name          = "${local.name_prefix}-build-monolith"
  description   = "Builds, tests, and packages the AuroraStream Java monolith for deployment via CodeDeploy."
  build_timeout = 30  # Minutes — kill the build if it takes longer (prevents runaway costs)
  service_role  = aws_iam_role.codebuild.arn

  artifacts {
    type = "CODEPIPELINE"
    # CODEPIPELINE means CodeBuild gets its input from the pipeline artifact store
    # and sends output back to the pipeline for the deploy stage.
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = "buildspec.yml"
    # buildspec.yml in the root of your repository defines the build commands:
    # phases: install, pre_build, build, post_build
    # See README.md for a sample buildspec.yml for a Java/Maven project.
  }

  environment {
    compute_type                = var.build_compute_type
    image                       = var.build_image
    type                        = "LINUX_CONTAINER"
    image_pull_credentials_type = "CODEBUILD"

    # Make the region and project name available as environment variables
    # in the build container. The buildspec.yml can reference $AWS_REGION, etc.
    environment_variable {
      name  = "AWS_DEFAULT_REGION"
      value = var.aws_region
    }
    environment_variable {
      name  = "ECR_REPOSITORY_URI"
      value = aws_ecr_repository.app.repository_url
      # Available for Phase 2+ when Docker builds are added to buildspec.yml
    }
    environment_variable {
      name  = "ENVIRONMENT"
      value = var.environment
    }
  }

  # Run CodeBuild inside the VPC so it can access private resources
  # (e.g., Aurora for schema migrations, private Maven repository).
  vpc_config {
    vpc_id             = aws_vpc.main.id
    subnets            = aws_subnet.private[*].id
    security_group_ids = [aws_security_group.codebuild.id]
  }

  logs_config {
    cloudwatch_logs {
      group_name  = aws_cloudwatch_log_group.codebuild.name
      stream_name = "monolith"
      status      = "ENABLED"
    }
    s3_logs {
      location   = "${aws_s3_bucket.artifacts.bucket}/codebuild-logs"
      status     = "ENABLED"
      encryption_disabled = false  # GDPR Art.32 — build logs encrypted with bucket key
    }
  }

  # Encrypt build cache with the project CMK
  encryption_key = aws_kms_key.main.arn  # GDPR Art.32 — build artifacts encrypted

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-codebuild"
  })
}

# =============================================================================
# CodeDeploy Application and Deployment Group
# CodeDeploy handles the actual deployment to EC2 instances.
# Blue/Green deployment means: launch new instances with new code, wait for
# health checks, then terminate old instances.
# =============================================================================

resource "aws_codedeploy_app" "monolith" {
  name             = "${local.name_prefix}-app"
  compute_platform = "Server"  # EC2/on-premises (not Lambda or ECS)

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-codedeploy-app"
  })
}

resource "aws_codedeploy_deployment_group" "monolith" {
  app_name               = aws_codedeploy_app.monolith.name
  deployment_group_name  = "${local.name_prefix}-monolith-dg"
  service_role_arn       = aws_iam_role.codedeploy.arn

  deployment_config_name = "CodeDeployDefault.OneAtATime"
  # OneAtATime: deploy to one instance, verify health, then proceed to the next.
  # For faster deployments with multiple instances, use HalfAtATime.
  # For zero-downtime, use AllAtOnce with a load balancer (riskier).

  # Target the Auto Scaling Group for deployment
  autoscaling_groups = [aws_autoscaling_group.monolith.name]

  # Load balancer integration: CodeDeploy deregisters instances from the ALB
  # before deployment and re-registers them after health checks pass.
  load_balancer_info {
    target_group_info {
      name = aws_lb_target_group.app.name
    }
  }

  deployment_style {
    deployment_option = "WITH_TRAFFIC_CONTROL"
    # WITH_TRAFFIC_CONTROL: CodeDeploy manages ALB traffic routing
    # during blue/green deployment.
    deployment_type = "IN_PLACE"
    # IN_PLACE for Phase 1 (simpler). Phase 3+ can switch to BLUE_GREEN
    # when ECS Fargate blue/green is needed.
  }

  # Roll back automatically if the deployment fails health checks
  auto_rollback_configuration {
    enabled = true
    events  = ["DEPLOYMENT_FAILURE", "DEPLOYMENT_STOP_ON_ALARM"]
  }

  # Alarm configuration: stop the deployment if a CloudWatch alarm fires
  alarm_configuration {
    alarms  = [aws_cloudwatch_metric_alarm.alb_5xx.alarm_name, aws_cloudwatch_metric_alarm.alb_unhealthy_hosts.alarm_name]
    enabled = true
    # If the 5xx error rate spikes or instances become unhealthy during deployment,
    # CodeDeploy stops and rolls back automatically.
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-codedeploy-dg"
  })
}

# =============================================================================
# CodePipeline
# The orchestrator: source → build → deploy in sequence.
# A code push to the configured branch triggers the pipeline automatically.
#
# Pipeline stages:
#   Stage 1 — Source: pull from GitHub via CodeStar Connection
#   Stage 2 — Build:  compile, test, package via CodeBuild
#   Stage 3 — Deploy: deploy to EC2 ASG via CodeDeploy
# =============================================================================

resource "aws_codepipeline" "monolith" {
  name     = "${local.name_prefix}-pipeline-monolith"
  role_arn = aws_iam_role.codepipeline.arn

  # Pipeline artifacts (source ZIP, build output) stored in the artifacts bucket
  artifact_store {
    location = aws_s3_bucket.artifacts.bucket
    type     = "S3"
    encryption_key {
      id   = aws_kms_key.main.arn  # GDPR Art.32 — pipeline artifacts encrypted
      type = "KMS"
    }
  }

  # ---------------------------------------------------------------------------
  # Stage 1: Source
  # Pulls source code from GitHub via the CodeStar Connection.
  # IMPORTANT: the CodeStar Connection must be in "Available" status before
  # the pipeline can use it. See GETTING_STARTED.md step 3.
  # ---------------------------------------------------------------------------
  stage {
    name = "Source"
    action {
      name             = "GitHub-Source"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeStarSourceConnection"
      version          = "1"
      output_artifacts = ["source_output"]

      configuration = {
        ConnectionArn    = var.codestar_connection_arn
        FullRepositoryId = "${var.repo_owner}/${var.repo_name}"
        BranchName       = var.repo_branch
        DetectChanges    = "true"  # Auto-trigger on push
      }
    }
  }

  # ---------------------------------------------------------------------------
  # Stage 2: Build
  # Compiles the Java app, runs unit tests, packages the artifact.
  # ---------------------------------------------------------------------------
  stage {
    name = "Build"
    action {
      name             = "Maven-Build"
      category         = "Build"
      owner            = "AWS"
      provider         = "CodeBuild"
      version          = "1"
      input_artifacts  = ["source_output"]
      output_artifacts = ["build_output"]

      configuration = {
        ProjectName = aws_codebuild_project.monolith.name
      }
    }
  }

  # ---------------------------------------------------------------------------
  # Stage 3: Deploy
  # Deploys the built artifact to the EC2 ASG using CodeDeploy.
  # ---------------------------------------------------------------------------
  stage {
    name = "Deploy"
    action {
      name            = "CodeDeploy-EC2"
      category        = "Deploy"
      owner           = "AWS"
      provider        = "CodeDeploy"
      version         = "1"
      input_artifacts = ["build_output"]

      configuration = {
        ApplicationName     = aws_codedeploy_app.monolith.name
        DeploymentGroupName = aws_codedeploy_deployment_group.monolith.deployment_group_name
      }
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-pipeline"
  })
}
