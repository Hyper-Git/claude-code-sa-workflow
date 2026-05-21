# AuroraStream Phase 1 — Terraform Infrastructure

**Phase:** 1 — IaC Foundation and Operational Stabilisation  
**Architecture option:** Option B — Balanced (Strangler-Fig + ECS Fargate)  
**Primary region:** eu-west-1 (Ireland) — GDPR data residency  
**Terraform version:** >= 1.6.0  
**Last updated:** 2026-05-19

---

## What This Provisions

| Resource | Description |
|----------|-------------|
| VPC (eu-west-1) | 3-tier network: public (ALB), private (EC2), data (RDS + Redis) |
| Subnets × 6 | 2 public + 2 private + 2 data, across 2 AZs for high availability |
| NAT Gateways × 2 | One per AZ — HA egress for private subnets (EC2 → internet) |
| Application Load Balancer | HTTPS termination, health checks, access logs to S3 |
| EC2 Auto Scaling Group | Java monolith on r6i.large, CodeDeploy-managed blue/green deployments |
| RDS Aurora PostgreSQL | Schema-compatible with existing PostgreSQL; Multi-AZ writer + reader |
| ElastiCache Redis | Multi-AZ replication group; TLS + KMS encryption |
| KMS CMK | Single-region key (eu-west-1) for all encryption at rest (GDPR Art.32) |
| S3 (artifacts) | CodePipeline artifacts and build outputs; KMS-encrypted |
| S3 (logs) | ALB access logs, log archives; KMS-encrypted; lifecycle to Glacier |
| CodePipeline | GitHub → CodeBuild → CodeDeploy automated pipeline |
| CodeBuild | Maven build in VPC; Java 17; outputs artifact for CodeDeploy |
| CodeDeploy | Blue/green deployment to EC2 ASG; auto-rollback on alarm |
| ECR repository | Phase 2+ — ready for Fargate container images |
| CloudWatch log groups | Application, VPC Flow Logs, RDS, CodeBuild — all KMS-encrypted |
| CloudWatch dashboard | Phase 1 health overview (ALB, EC2, Aurora, Redis) |
| CloudWatch alarms (6) | ALB 5xx, unhealthy hosts, EC2 CPU, Aurora CPU, RDS storage, Redis memory |
| SNS alerts topic | Alarm notifications; add subscriptions in console |
| AWS Budgets alert | Monthly spend alert at 80% and 100% of configured limit |
| X-Ray sampling rule | 5% sampling rate for distributed traces from the Java app |
| VPC Flow Logs | All accepted and rejected traffic; delivered to CloudWatch |
| IAM roles (6) | EC2, CodePipeline, CodeBuild, CodeDeploy, VPC Flow Logs, RDS Monitoring |
| Security groups (5) | ALB, EC2, RDS, Redis, CodeBuild — explicit least-privilege rules |

---

## What Is NOT Included (Deliberately Out of Scope)

The following components are intentionally excluded from Phase 1. They are introduced in later phases after Phase 1 is validated.

| Component | Phase | Reason excluded from Phase 1 |
|-----------|-------|-------------------------------|
| ECS Fargate cluster and services | Phase 3 | Strangler-fig: monolith must be stable first |
| API Gateway (proxy facade) | Phase 3 | Proxy layer added after CI/CD and observability are operational |
| Aurora Global Database (eu-central-1 secondary) | Phase 4 | Cross-region DR after team is comfortable with Aurora operations |
| ElastiCache Serverless | Phase 4 | Evaluate after Phase 1 traffic baseline is known |
| AWS Elemental MediaLive / MediaConvert / MediaPackage | Phase 2 | Media pipeline extracted after monolith stabilisation |
| CloudFront + Origin Shield | Phase 2 | CDN introduced with media pipeline |
| AWS WAF | Phase 5 | Tune against stable traffic patterns; not Phase 1 |
| Amazon GuardDuty | Phase 5 | Enable in Phase 1 at network level (low effort); WAF tuning in Phase 5 |
| AWS Security Hub | Phase 5 | Comprehensive posture post-decomposition |
| AWS Direct Connect | Prerequisite | Order separately if on-prem topology is confirmed; 4–8 week lead time |
| SCP (Service Control Policy) | Phase 1 manual step | AWS Organization setup — manual step; see GETTING_STARTED.md |

---

## Architecture Constraints Encoded

- **eu-west-1 only:** All resources deploy to eu-west-1. Backend state is also in eu-west-1. KMS key is single-region. No cross-region replication in Phase 1.
- **GDPR Art.32 encryption at rest:** Every stateful resource (Aurora, ElastiCache, S3, CloudWatch Logs, EBS, ECR) uses the project KMS CMK. AWS-managed keys are not used.
- **Least-privilege IAM:** All IAM policies are scoped to specific actions on specific resource ARNs. Wildcard resources (`*`) appear only where AWS requires them (CloudWatch PutMetricData, ec2:Describe*), and are commented explaining the reason.
- **No public IPs on EC2:** EC2 instances live in private subnets, never receive public IPs. All inbound traffic flows through the ALB.
- **Explicit egress rules:** Security groups specify egress rules explicitly; no implicit allow-all egress on sensitive tiers.

---

## Prerequisites (Complete Before `terraform init`)

See **GETTING_STARTED.md** for step-by-step instructions. Summary:

1. AWS CLI configured with `aws configure` (eu-west-1 region)
2. Terraform >= 1.6.0 installed
3. S3 state bucket created manually: `aurorastream-terraform-state`
4. DynamoDB lock table created manually: `aurorastream-terraform-locks`
5. CodeStar Connection to GitHub created and set to "Available"
6. ACM certificate for your domain imported/issued in eu-west-1
7. EC2 Key Pair created (optional — SSM Session Manager recommended instead)
8. `terraform.tfvars` file created from `terraform.tfvars.example`

---

## Usage

```bash
# 1. Initialise Terraform (downloads providers, configures backend)
terraform init

# 2. Preview what will be created (dry run — makes no changes)
terraform plan -out=phase1.tfplan

# 3. Review the plan output carefully, then apply
terraform apply phase1.tfplan

# 4. Get the ALB hostname to configure DNS
terraform output alb_dns_name

# 5. Get Aurora connection details for the app
terraform output aurora_cluster_endpoint
terraform output aurora_master_user_secret_arn

# 6. Get the CloudWatch dashboard URL
terraform output cloudwatch_dashboard_url
```

---

## After `terraform apply` — Manual Steps Required

Terraform automates infrastructure provisioning, but some steps require manual action:

| Step | Where | Why not in Terraform |
|------|--------|----------------------|
| Add email subscription to SNS alerts topic | SNS console | AWS sends a confirmation email — requires human click |
| Create CNAME/Alias DNS record pointing to ALB | Your DNS provider | External DNS is outside this Terraform scope |
| Update application.properties with Aurora/Redis endpoints | App source code | Application configuration — not infrastructure |
| Retrieve Aurora master password from Secrets Manager | Secrets Manager console | Use: `aws secretsmanager get-secret-value --secret-id <arn>` |
| Add buildspec.yml to the application repository | GitHub | Build definition lives in the application repo, not here |
| Deploy the CodeDeploy appspec.yml to the application repository | GitHub | Deployment hooks live in the application repo |
| Set up AWS Organization SCP for region restriction | AWS Organizations | Requires AWS Organizations admin access |

---

## Sample buildspec.yml for Java/Maven

Add this file as `buildspec.yml` in the root of the application repository:

```yaml
version: 0.2

phases:
  install:
    runtime-versions:
      java: corretto17
  pre_build:
    commands:
      - echo Build started on `date`
      - mvn --version
  build:
    commands:
      - echo Running unit tests
      - mvn test
      - echo Building the WAR/JAR file
      - mvn package -DskipTests
  post_build:
    commands:
      - echo Build completed on `date`

artifacts:
  files:
    - target/aurorastream-*.jar
    - appspec.yml
    - scripts/**/*
  discard-paths: no
```

---

## GDPR Compliance Controls

| GDPR Article | Control | Where in Terraform |
|-------------|---------|-------------------|
| Art.32 — encryption at rest | KMS CMK on all stateful resources | `data.tf` — `aws_kms_key.main` |
| Art.32 — encryption in transit | TLS 1.3 on ALB; TLS on ElastiCache Redis | `compute.tf` — listener ssl_policy; `data.tf` — transit_encryption_enabled |
| Art.3/44 — data residency | eu-west-1 only; single-region KMS key; no cross-region replication | `main.tf` — provider region; `data.tf` — kms multi_region=false |
| Art.5 — data minimisation | S3 lifecycle policies expire artifacts (90 days) and logs (365 days) | `data.tf` — lifecycle configurations |
| Art.30 — records of processing | GDPRScope=true tag on all resources; VPC Flow Logs; CloudWatch Logs | `locals.tf` — common_tags; `vpc.tf` — flow logs |
| Art.32 — audit trail | VPC Flow Logs to CloudWatch; RDS audit logs; ALB access logs to S3 | `vpc.tf`, `data.tf`, `compute.tf` |

---

## Cost Estimate (Phase 1 Steady State)

Based on eu-west-1 on-demand pricing as of 2026-05-19. [ASSUMPTION: sizing is indicative — right-size after 30 days of CloudWatch metrics.]

| Component | Monthly estimate |
|-----------|-----------------|
| EC2 r6i.large × 2 (baseline) | ~$240 |
| ALB (0.008/LCU-hour + fixed) | ~$60–150 |
| RDS Aurora db.r6g.large × 2 | ~$400–600 |
| ElastiCache cache.r6g.large × 2 | ~$280–360 |
| NAT Gateways × 2 | ~$130 |
| S3 (artifacts + logs) | ~$30–80 |
| CloudWatch (logs + metrics + alarms) | ~$50–150 |
| CodeBuild + CodePipeline | ~$30–80 |
| KMS (API calls) | ~$10–30 |
| **Total Phase 1 estimate** | **~$1,230–$1,820/month** |

Reserve 1-year EC2 and RDS Reserved Instances after 30 days of baseline metrics to reduce compute costs by ~30–40%.

---

## File Structure

```
terraform/
  main.tf                  Provider config, S3 backend, shared data sources
  variables.tf             All input variables with types and descriptions
  outputs.tf               Key resource outputs (ARNs, endpoints, URLs)
  locals.tf                name_prefix, common_tags, derived values
  vpc.tf                   VPC, subnets, route tables, NAT gateways, flow logs
  security.tf              Security groups for ALB, EC2, RDS, Redis, CodeBuild
  iam.tf                   Service IAM roles (EC2, CodePipeline, CodeBuild, CodeDeploy)
  data.tf                  KMS CMK, S3 buckets, Aurora PostgreSQL, ElastiCache Redis
  compute.tf               EC2 ASG, launch template, ALB, target group, listeners
  observability.tf         CloudWatch log groups, dashboard, alarms, SNS, X-Ray, Budgets
  cicd.tf                  CodePipeline, CodeBuild, CodeDeploy, ECR
  README.md                This file
  GETTING_STARTED.md       Step-by-step setup guide for a team with zero IaC experience
  terraform.tfvars.example Example variable values — copy to terraform.tfvars
```
