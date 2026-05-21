# ADR-007: Infrastructure as Code Tooling — Terraform
**Date:** 2026-05-19
**Status:** Proposed
**Deciders:** SA + Sofia Nguyen (Engineering Lead)

## Context
AuroraStream has no IaC today — all infrastructure is provisioned manually. Sofia described deployments as "a gamble," and the absence of reproducible infrastructure is a root cause of both deployment risk and the inability to establish a DR environment. Introducing IaC is a Phase 1 priority and a prerequisite for everything that follows. The team has zero IaC experience, making the choice of tooling critical: it must be learnable within the Phase 1 timeline (~10 weeks) and must not add operational complexity that consumes the 30% modernisation capacity Sofia has available.

## Decision
We will use Terraform (HashiCorp) as the IaC tooling for all infrastructure provisioning, with a modular file structure (one file per concern) and S3 + DynamoDB remote state backend in eu-west-1.

## Rationale
Terraform's HCL syntax has the lowest barrier to entry for engineers transitioning from manual AWS Console provisioning — the declarative model ("here is the state I want") is more intuitive for teams new to IaC than imperative models. Terraform has the largest community and documentation footprint of any IaC tool, meaning Sofia's team will find answers to their specific questions without needing to consult AWS-specific CDK or CloudFormation documentation. Terraform is cloud-agnostic — if AuroraStream's cloud provider relationship changes or a future CISO requires a multi-cloud DR posture, the Terraform codebase is portable (with module changes). The modular structure (one file per concern: vpc.tf, compute.tf, data.tf, cdn.tf) constrains blast radius — a misconfiguration in cdn.tf cannot affect data.tf — which is the right operational model for a team learning IaC on a live production migration.

## Alternatives Considered

### AWS CDK (Cloud Development Kit)
- **Why rejected:** CDK requires programming language proficiency (TypeScript/Python) as a prerequisite for writing infrastructure. Sofia's team are Java engineers — switching to TypeScript IaC adds a language context-switch on top of the IaC conceptual shift. CDK's generated CloudFormation output is difficult to inspect and debug for teams unfamiliar with the tool, increasing the risk that Sofia's team cannot diagnose a deployment failure without specialist help. CDK is the right choice when a team already has strong TypeScript/Python skills and wants to model complex infrastructure programmatically — this is not AuroraStream's starting position.

### AWS CloudFormation
- **Why rejected:** CloudFormation's JSON/YAML syntax is verbose and its error messages are notoriously unhelpful for debugging — a significant disadvantage for a team with no IaC experience. CloudFormation is AWS-only, eliminating the cross-provider portability that Terraform provides. The AWS Solutions Library templates (Live Streaming on AWS) are CDK/CloudFormation, but these will be used as reference patterns and wrapped in Terraform modules rather than deployed directly.

### Pulumi
- **Why rejected:** Pulumi uses general-purpose programming languages (Python, Go, TypeScript) — same language-prerequisite issue as CDK. Community is smaller than Terraform; fewer existing modules for AWS services. Not a meaningful advantage over Terraform for a team starting from zero IaC experience.

## Consequences

### Positive
- HCL syntax is learnable; team can contribute to IaC within 4–6 weeks of ramp
- Modular structure isolates blast radius per concern during initial adoption
- S3 + DynamoDB remote state enables collaborative IaC — multiple engineers can apply changes without state conflicts
- Terraform plan output gives explicit preview of changes before apply, which is the safety mechanism Sofia's team currently lacks entirely
- Cross-provider portability preserves exit strategy

### Negative / Trade-offs
- Terraform state management requires discipline — state file corruption or lock table issues can block deployments. Mitigation: remote state in S3 (versioned) with DynamoDB lock from day one
- HashiCorp's BSL licence change (2023) affects commercial redistribution — no impact for AuroraStream's internal use, but worth noting for future product bundling
- Terraform does not natively manage all AWS service configurations (e.g. some MediaLive channel configurations require custom resource workarounds or CDK for complex constructs)

### Risks
- [RISK: IaC adoption velocity — teams new to IaC frequently underestimate the time required to write, review, and debug the first modules. Mitigation: dedicate 10–15% of Phase 1 engineering capacity to IaC ramp, starting with the simplest resources (S3, IAM, VPC) before progressing to stateful services (RDS, ElastiCache).]
- [RISK: State drift — if manual Console changes are made during the migration (common in teams learning IaC), Terraform state diverges from actual infrastructure. Mitigation: establish a policy from Phase 1 that all infrastructure changes go through Terraform; use AWS Config to detect and alert on out-of-band changes.]

## Review Triggers
- If Sofia's team hires an engineer with CDK or Pulumi expertise, evaluate whether to consolidate tooling
- If a compliance requirement mandates GitOps with policy-as-code (OPA/Sentinel), evaluate Terraform Cloud or Atlantis for plan/apply workflow enforcement
