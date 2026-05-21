# =============================================================================
# locals.tf — Derived values computed once and reused everywhere
# Locals avoid repeating the same expression in multiple resource blocks.
# If you need to change a naming pattern, change it here — not in every file.
# =============================================================================

locals {
  # ---------------------------------------------------------------------------
  # name_prefix: prepended to every resource name
  # Pattern: "<project>-<environment>" e.g. "aurorastream-dev"
  # All AWS resource names derive from this so filtering in the console is easy.
  # ---------------------------------------------------------------------------
  name_prefix = "${var.project}-${var.environment}"

  # ---------------------------------------------------------------------------
  # common_tags: applied to every resource via the "tags" argument
  # Tags are critical for cost allocation, compliance reporting, and Ravi's
  # audit requirements. Never create a resource without these tags.
  #
  # GDPRScope=true flags all resources that store or process EU personal data —
  # used to generate the data inventory required for GDPR Art.30 (Records of
  # processing activities).
  # ---------------------------------------------------------------------------
  common_tags = {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "terraform"
    GDPRScope   = "true"        # GDPR Art.30 — data inventory marker
    Phase       = "1"
  }

  # ---------------------------------------------------------------------------
  # Availability zones: always 2, always from the provider region
  # Using a data source here (see vpc.tf) ensures we never hardcode AZ names.
  # AZ names are account-specific — eu-west-1a in one account may be eu-west-1b
  # in another. The data source resolves the correct names for this account.
  # ---------------------------------------------------------------------------
  az_count = 2

  # ---------------------------------------------------------------------------
  # Bucket names: globally unique by embedding project + environment
  # The random suffix (from variables.tf) guards against name collisions.
  # ---------------------------------------------------------------------------
  artifacts_bucket_name = var.artifacts_bucket_suffix != "" ? (
    "${local.name_prefix}-artifacts-${var.artifacts_bucket_suffix}"
  ) : "${local.name_prefix}-artifacts"

  logs_bucket_name = var.artifacts_bucket_suffix != "" ? (
    "${local.name_prefix}-logs-${var.artifacts_bucket_suffix}"
  ) : "${local.name_prefix}-logs"
}
