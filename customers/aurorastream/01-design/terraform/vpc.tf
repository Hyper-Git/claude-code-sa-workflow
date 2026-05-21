# =============================================================================
# vpc.tf — Virtual Private Cloud (networking foundation)
#
# This file creates the network that everything else runs inside.
# Think of the VPC as the private data-centre network in the cloud.
#
# Three subnet tiers (all replicated across 2 AZs for high availability):
#   - Public subnets   : ALB (load balancer) + NAT Gateways live here
#   - Private subnets  : EC2 monolith instances live here (no direct internet)
#   - Data subnets     : RDS Aurora + ElastiCache live here (most isolated)
#
# Internet path for EC2 instances:
#   EC2 (private) → NAT Gateway (public) → Internet Gateway → Internet
#   EC2 never gets a public IP. All inbound traffic goes through the ALB.
# =============================================================================

# =============================================================================
# VPC
# =============================================================================

resource "aws_vpc" "main" {
  # The CIDR block is the IP address range for the entire VPC.
  # 10.0.0.0/16 = 65,536 IP addresses — more than enough for Phase 1–5.
  cidr_block = var.vpc_cidr

  # enable_dns_hostnames is required for RDS and ElastiCache to get
  # resolvable DNS names (e.g., my-cluster.abc.eu-west-1.rds.amazonaws.com)
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-vpc"
  })
}

# =============================================================================
# Internet Gateway
# The IGW is the door between the VPC and the public internet.
# Public subnets route their default traffic (0.0.0.0/0) through this gateway.
# Private and data subnets do NOT route through the IGW directly.
# =============================================================================

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-igw"
  })
}

# =============================================================================
# Public Subnets (1 per AZ)
# ALB and NAT Gateways are placed here.
# map_public_ip_on_launch = false because only the NAT Gateway needs a public IP.
# =============================================================================

resource "aws_subnet" "public" {
  count = local.az_count

  vpc_id = aws_vpc.main.id
  # Pick the Nth CIDR from the list (index 0 → AZ-a, index 1 → AZ-b)
  cidr_block        = var.public_subnet_cidrs[count.index]
  availability_zone = data.aws_availability_zones.available.names[count.index]

  # Do NOT auto-assign public IPs — only the EIP on the NAT Gateway gets one
  map_public_ip_on_launch = false

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-public-${count.index + 1}"
    Tier = "public"
  })
}

# =============================================================================
# Private Subnets (1 per AZ) — EC2 monolith tier
# No direct internet access. Outbound traffic routes through NAT Gateway.
# =============================================================================

resource "aws_subnet" "private" {
  count = local.az_count

  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_cidrs[count.index]
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-private-${count.index + 1}"
    Tier = "private"
  })
}

# =============================================================================
# Data Subnets (1 per AZ) — database and cache tier
# Most isolated tier. No internet access at all (not even via NAT).
# RDS and ElastiCache only need to talk to the compute tier within the VPC.
# =============================================================================

resource "aws_subnet" "data" {
  count = local.az_count

  vpc_id            = aws_vpc.main.id
  cidr_block        = var.data_subnet_cidrs[count.index]
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-data-${count.index + 1}"
    Tier = "data"
  })
}

# =============================================================================
# Elastic IPs for NAT Gateways
# NAT Gateways need a static public IP (EIP) so outbound traffic has a
# predictable source address (useful for allow-listing with third-party APIs).
# =============================================================================

resource "aws_eip" "nat" {
  count = local.az_count

  domain = "vpc"

  # EIPs must be created after the Internet Gateway or Terraform may fail
  depends_on = [aws_internet_gateway.main]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-nat-eip-${count.index + 1}"
  })
}

# =============================================================================
# NAT Gateways (1 per AZ = High Availability)
#
# COST NOTE for Elena: Two NAT Gateways cost ~$65/month each ($130/month total)
# plus data processing charges. A single NAT Gateway costs half but means all
# private subnet traffic in both AZs crosses to the other AZ's NAT Gateway if
# one AZ fails — acceptable for dev, but defeats Multi-AZ for prod.
#
# This configuration uses 1 NAT Gateway per AZ for production-grade HA.
# For a dev environment, comment out the second NAT Gateway and update the
# private route table to point all traffic to nat[0].
# =============================================================================

resource "aws_nat_gateway" "main" {
  count = local.az_count

  # Each NAT Gateway goes in a public subnet (that's where the IGW route is)
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id

  depends_on = [aws_internet_gateway.main]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-nat-${count.index + 1}"
  })
}

# =============================================================================
# Route Tables
# A route table is a set of rules (routes) that control where network traffic
# is directed. Each subnet is associated with exactly one route table.
# =============================================================================

# Public route table — sends 0.0.0.0/0 (all internet traffic) to the IGW
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-rt-public"
  })
}

# Private route tables (one per AZ) — sends 0.0.0.0/0 to the AZ-local NAT GW
# Using per-AZ route tables means AZ-1 traffic exits via AZ-1's NAT Gateway.
# If AZ-1 fails, AZ-2 is completely unaffected — true Multi-AZ isolation.
resource "aws_route_table" "private" {
  count  = local.az_count
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main[count.index].id
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-rt-private-${count.index + 1}"
  })
}

# Data route table — NO internet route (intentional)
# The data tier (RDS, ElastiCache) should never initiate or receive internet
# traffic. Removing the route is a defence-in-depth control (GDPR Art.32).
resource "aws_route_table" "data" {
  vpc_id = aws_vpc.main.id
  # No routes added — only the default "local" VPC route is implicitly present

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-rt-data"
  })
}

# =============================================================================
# Route Table Associations
# Each subnet must be associated with a route table, otherwise AWS applies the
# default VPC route table which has broader access than we want.
# =============================================================================

resource "aws_route_table_association" "public" {
  count          = local.az_count
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  count          = local.az_count
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

resource "aws_route_table_association" "data" {
  count          = local.az_count
  subnet_id      = aws_subnet.data[count.index].id
  route_table_id = aws_route_table.data.id
}

# =============================================================================
# VPC Flow Logs
# Flow logs record all accepted and rejected network traffic in the VPC.
# Required by Ravi (CISO) for audit visibility ("no black-box services").
# They help diagnose security incidents and prove compliance to auditors.
# =============================================================================

resource "aws_flow_log" "vpc" {
  iam_role_arn    = aws_iam_role.flow_logs.arn
  log_destination = aws_cloudwatch_log_group.vpc_flow_logs.arn
  traffic_type    = "ALL"   # Capture both ACCEPTED and REJECTED traffic
  vpc_id          = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-flow-logs"
  })
}
