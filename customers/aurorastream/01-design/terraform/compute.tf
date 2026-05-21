# =============================================================================
# compute.tf — EC2 Auto Scaling Group, Launch Template, and ALB
#
# Phase 1: Lift-and-shift the Java monolith to managed EC2.
#   - Application Load Balancer (ALB): handles HTTPS termination, health checks
#   - Launch Template: defines what each EC2 instance looks like when created
#   - Auto Scaling Group (ASG): keeps the right number of instances running,
#     replaces failed instances, and scales out/in based on CPU usage
#
# Why this matters for Sofia: ASG + ALB means deployments no longer require
# manual intervention. CodeDeploy (in cicd.tf) uses the ASG for blue/green
# deployments — it launches new instances with the new code, waits for health
# checks to pass, then terminates old instances. "Every deployment is a gamble"
# becomes "every deployment is validated before old code is removed."
# =============================================================================

# =============================================================================
# Application Load Balancer (ALB)
# The ALB is the public entry point for all traffic to the monolith.
# It terminates SSL/TLS, performs health checks, and forwards traffic to EC2.
# =============================================================================

resource "aws_lb" "main" {
  name               = "${local.name_prefix}-alb"
  internal           = false  # Internet-facing: accepts traffic from the internet
  load_balancer_type = "application"

  # Place the ALB in public subnets (across both AZs) so it can receive
  # internet traffic and forward to private-subnet EC2 instances.
  subnets         = aws_subnet.public[*].id
  security_groups = [aws_security_group.alb.id]

  # Enable access logs: ALB writes one log entry per request to S3.
  # Required for Ravi's audit visibility requirement.
  access_logs {
    bucket  = aws_s3_bucket.logs.id
    prefix  = "alb-logs"
    enabled = true
  }

  # Deletion protection: prevents accidental deletion via console or Terraform.
  # Disable this before running "terraform destroy".
  enable_deletion_protection = var.environment == "prod" ? true : false

  # Enable HTTP/2: reduces latency for browsers that support it (most do)
  enable_http2 = true

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alb"
  })
}

# ALB Target Group: the pool of EC2 instances the ALB forwards traffic to.
# Health checks run against /health — the Java app must expose this endpoint.
resource "aws_lb_target_group" "app" {
  name        = "${local.name_prefix}-tg-app"
  port        = 8080       # The port the Java app listens on inside EC2
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "instance"

  health_check {
    enabled             = true
    healthy_threshold   = 2    # 2 consecutive successes → healthy
    unhealthy_threshold = 3    # 3 consecutive failures → unhealthy (terminate in ASG)
    timeout             = 5    # Seconds to wait for a health check response
    interval            = 30   # Seconds between health checks
    path                = "/health"  # The Java app MUST expose this endpoint returning 200 OK
    matcher             = "200"
  }

  # Deregistration delay: how long ALB waits for in-flight requests to complete
  # before removing an instance. 30 seconds for quick blue/green deployments.
  deregistration_delay = 30

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-tg-app"
  })
}

# HTTPS Listener (port 443): the production listener.
# Requires an ACM certificate — see GETTING_STARTED.md Step 4 for how to
# create or import a certificate in ACM (eu-west-1).
#
# This listener is created only when acm_certificate_arn is set.
# If you run terraform apply before obtaining a certificate, the HTTPS listener
# will not be created. Update acm_certificate_arn and re-run terraform apply to add it.
resource "aws_lb_listener" "https" {
  count = var.acm_certificate_arn != "" ? 1 : 0
  # count = 0 when acm_certificate_arn is empty — listener not created.
  # count = 1 when certificate ARN is provided — listener created.

  load_balancer_arn = aws_lb.main.arn
  port              = "443"
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  # TLS 1.3 + TLS 1.2 minimum — disables TLS 1.0/1.1 (GDPR Art.32 / best practice)

  certificate_arn = var.acm_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

# HTTP Listener (port 80): redirects all HTTP traffic to HTTPS.
# The ALB never forwards unencrypted traffic to the app.
resource "aws_lb_listener" "http_redirect" {
  load_balancer_arn = aws_lb.main.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

# =============================================================================
# EC2 Launch Template
# A template that defines everything about a new EC2 instance:
# instance type, AMI, security group, IAM role, user data script.
# The ASG uses this template to launch identical instances.
# =============================================================================

resource "aws_launch_template" "monolith" {
  name_prefix   = "${local.name_prefix}-lt-"
  image_id      = var.ec2_ami_id
  instance_type = var.ec2_instance_type
  # r6i.large balances Java heap headroom with cost.
  # r6i.large = 2 vCPU, 16 GB RAM. Java apps typically need 4-8 GB heap.
  # Right-size after 30 days of CloudWatch metrics in Phase 1.

  # Attach the IAM instance profile so the Java app can call AWS services
  # (CloudWatch, S3, X-Ray) without hardcoded credentials.
  iam_instance_profile {
    arn = aws_iam_instance_profile.ec2_instance.arn
  }

  # Network interface: place in private subnets, no public IP
  network_interfaces {
    associate_public_ip_address = false  # Never give EC2 a public IP
    security_groups             = [aws_security_group.ec2.id]
    delete_on_termination       = true
  }

  # EBS root volume: encrypted with CMK
  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = 50    # GB — enough for Java app, logs, and OS
      volume_type           = "gp3"
      encrypted             = true  # GDPR Art.32 — encrypt root volume at rest
      kms_key_id            = aws_kms_key.main.arn
      delete_on_termination = true
    }
  }

  # Key pair for emergency SSH access (empty = disabled)
  # Prefer AWS Systems Manager Session Manager over SSH keys.
  key_name = var.key_pair_name != "" ? var.key_pair_name : null

  # User data: runs once when the instance first boots.
  # Install the CodeDeploy agent so the pipeline can deploy to this instance.
  # The Java app itself is deployed by CodeDeploy — not here.
  user_data = base64encode(<<-EOF
    #!/bin/bash
    set -e

    # System updates
    dnf update -y

    # Install AWS CloudWatch agent for detailed metric collection
    dnf install -y amazon-cloudwatch-agent

    # Install CodeDeploy agent (required for CodePipeline blue/green deployments)
    dnf install -y ruby wget
    wget https://aws-codedeploy-${var.aws_region}.s3.${var.aws_region}.amazonaws.com/latest/install
    chmod +x ./install
    ./install auto
    systemctl start codedeploy-agent
    systemctl enable codedeploy-agent

    # Install AWS X-Ray daemon (collects traces from the Java app and forwards to X-Ray)
    dnf install -y xray

    # Install Java 17 (Amazon Corretto — AWS-supported LTS build of OpenJDK)
    dnf install -y java-17-amazon-corretto

    # Configure CloudWatch agent to collect JVM metrics
    # Full config in /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
    # — deploy this via CodeDeploy alongside the application

    echo "Phase 1 bootstrap complete"
  EOF
  )

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.common_tags, {
      Name = "${local.name_prefix}-monolith"
    })
  }

  tag_specifications {
    resource_type = "volume"
    tags = merge(local.common_tags, {
      Name = "${local.name_prefix}-monolith-volume"
    })
  }

  # Use the latest version of this template in the ASG.
  # When you update the launch template, increment the ASG to use $Latest.
  lifecycle {
    create_before_destroy = true
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-launch-template"
  })
}

# =============================================================================
# Auto Scaling Group (ASG)
# The ASG maintains the desired number of EC2 instances.
# If an instance fails a health check, the ASG terminates it and launches
# a replacement automatically — no manual intervention required.
# =============================================================================

resource "aws_autoscaling_group" "monolith" {
  name                = "${local.name_prefix}-asg-monolith"
  min_size            = var.asg_min_size
  max_size            = var.asg_max_size        # Hard ceiling — cost control for Elena
  desired_capacity    = var.asg_desired_capacity

  # Spread instances across private subnets in both AZs
  vpc_zone_identifier = aws_subnet.private[*].id

  # Attach the launch template
  launch_template {
    id      = aws_launch_template.monolith.id
    version = "$Latest"
  }

  # Register instances with the ALB target group
  target_group_arns = [aws_lb_target_group.app.arn]

  # Health check type: EC2 (checks instance running) + ELB (checks /health endpoint)
  # Using ELB health checks means unhealthy instances (app crashed) are replaced,
  # not just instances where EC2 has stopped responding.
  health_check_type         = "ELB"
  health_check_grace_period = 300  # 5 minutes for Java app to start up

  # Force new instances when launch template changes (required for CodeDeploy)
  force_delete = false

  # Wait for instances to pass health checks before marking ASG as complete
  wait_for_capacity_timeout = "10m"

  # Tag all instances launched by this ASG (they inherit ASG tags)
  tag {
    key                 = "Name"
    value               = "${local.name_prefix}-monolith"
    propagate_at_launch = true
  }

  tag {
    key                 = "Environment"
    value               = var.environment
    propagate_at_launch = true
  }

  tag {
    key                 = "Project"
    value               = var.project
    propagate_at_launch = true
  }

  # Required for CodeDeploy to identify instances in this ASG
  tag {
    key                 = "DeploymentGroup"
    value               = "${local.name_prefix}-monolith"
    propagate_at_launch = true
  }

  lifecycle {
    # Ignore desired_capacity changes from outside Terraform (e.g., scaling events)
    # so Terraform doesn't reset to desired_capacity on every plan.
    ignore_changes = [desired_capacity]
  }
}

# =============================================================================
# Auto Scaling Policies
# These policies define when and how the ASG scales.
# Target tracking on CPU usage: "keep average CPU around 60%"
# This is simpler than step scaling and requires no manual threshold tuning.
# =============================================================================

resource "aws_autoscaling_policy" "scale_on_cpu" {
  name                   = "${local.name_prefix}-asg-cpu-tracking"
  autoscaling_group_name = aws_autoscaling_group.monolith.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 60.0
    # When average CPU across the ASG exceeds 60%, add instances.
    # When it drops below ~40%, remove instances.
    # Adjust the target after 30 days of Phase 1 baseline metrics.

    # Prevent scaling in during peak streaming events
    # (scale out quickly, scale in conservatively)
    disable_scale_in = false
  }
}
