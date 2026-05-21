# =============================================================================
# main.tf — Provider configuration and Terraform remote state backend
#
# This file does three things:
#   1. Declares required providers and their versions
#   2. Configures the AWS provider (region, default tags)
#   3. Configures the S3 remote state backend
#
# IMPORTANT: The S3 bucket and DynamoDB table referenced in the backend block
# must exist BEFORE you run "terraform init". They are created manually once —
# see GETTING_STARTED.md for the exact AWS CLI commands.
# =============================================================================

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.50"
      # ~> 5.50 means "any 5.x.x version >= 5.50" — allows patch updates
      # but prevents breaking major/minor version bumps without a code change.
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
      # Used to generate unique suffixes for globally-unique resource names.
    }
  }

  # ---------------------------------------------------------------------------
  # Remote state backend — S3 + DynamoDB
  #
  # Why remote state?
  # - Allows the whole team to run Terraform from different machines
  # - State locking via DynamoDB prevents two people running "terraform apply"
  #   at the same time (which would corrupt the state file)
  # - S3 versioning means you can recover previous state if something goes wrong
  #
  # GDPR note: The state bucket stores resource ARNs and connection strings
  # but NOT passwords or KMS key material. Enable S3 server-side encryption
  # on the state bucket (done in GETTING_STARTED.md setup steps).
  #
  # These values must match the resources you created in GETTING_STARTED.md.
  # ---------------------------------------------------------------------------
  backend "s3" {
    bucket         = "aurorastream-terraform-state"    # Created manually — see GETTING_STARTED.md
    key            = "phase1/terraform.tfstate"        # Path within the bucket; change per environment
    region         = "eu-west-1"                       # GDPR Art.32 — state must reside in EU
    dynamodb_table = "aurorastream-terraform-locks"    # Created manually — see GETTING_STARTED.md
    encrypt        = true                              # GDPR Art.32 — state file encrypted at rest
  }
}

# =============================================================================
# AWS Provider
# =============================================================================

provider "aws" {
  region = var.aws_region
  # GDPR Art.3/Art.44 — eu-west-1 (Ireland) is the primary data residency
  # region. All resources created by this provider stay in this region.
  # Do not change aws_region to a non-EU region without a full compliance review.

  default_tags {
    # default_tags apply to every resource the provider creates.
    # This means even resources created with no "tags" block still get
    # the common tags — important for cost allocation and compliance.
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
      GDPRScope   = "true"    # GDPR Art.30 — data inventory marker
      Phase       = "1"
    }
  }
}

# =============================================================================
# Data sources used across multiple files
# Declared here once to avoid duplication.
# =============================================================================

# Current AWS account ID and region — used to build ARNs without hardcoding
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# Available AZs in the configured region
# We pick the first N (controlled by locals.az_count) so the same code works
# whether you deploy to eu-west-1 (3 AZs) or a region with only 2 AZs.
data "aws_availability_zones" "available" {
  state = "available"
}
