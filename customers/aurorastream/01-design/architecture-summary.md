# Architecture Summary: AuroraStream Entertainment
**Date:** 2026-05-19
**Prepared by:** SA
**Status:** Draft — pending Gate 2B review

## Client Overview
- **Company:** AuroraStream Entertainment, global streaming media & digital content delivery
- **Key Stakeholders:**
  - Elena Markovic (CTO) — Cost predictability: "We can't afford another runaway cloud bill"; wants 25% cost reduction and board-reportable modernisation wins before Q4 2026 budget opens
  - Dr. Ravi Patel (CISO) — EU data residency: "No customer data leaves the EU without explicit controls"; risk-averse following a prior incident with a migration that mishandled residency
  - Sofia Nguyen (Engineering Lead) — Team capacity: "We can't take on a migration that doubles our workload"; 12-person team at ~30% available capacity, zero IaC experience today

## Selected Architecture: Option B — Balanced: Strangler-Fig Modernisation

Option B uses a strangler-fig phased decomposition to incrementally replace AuroraStream's on-premises Java monolith and custom transcoding pipeline with AWS-managed services over 12–16 months, starting with a 90-day Phase 1 that delivers CI/CD stability, centralised observability, and IaC foundations before any major component is migrated. This approach was selected because it fits Sofia's 30% team capacity constraint (no big-bang migration, one component at a time), delivers Elena's first board-reportable wins well before Q4 budget opens, and enforces Ravi's EU data residency requirement from day one through Aurora Global Database EU-only replication and KMS single-region keys — addressing the prior incident that makes any weaker approach a reliable veto.

## Requirements Addressed

| Requirement | How Addressed |
|-------------|---------------|
| **FR-1: Content delivery with improved APAC performance** | CloudFront with Origin Shield in ap-southeast-1 (Singapore) collapses APAC edge requests into single EU-origin fetches; AWS-reported 56–67% p90 first-byte latency improvement for cross-region fetches; deployed in Phase 2 |
| **FR-2: CMS modernisation** | Strangler-fig decomposition in Phases 3–5 incrementally extracts CMS and content catalogue APIs from the monolith into ECS Fargate services; API Gateway proxy facade enables incremental cutover with rollback |
| **FR-3: Cost visibility and controls for live-event traffic** | AWS Budgets alerts scoped per MediaLive channel and CloudFront distribution (80% / 100% thresholds); QVBR encoding reduces CDN egress by up to 30%; MediaLive input-hours billing makes event costs pre-estimable; Cost Explorer tags per service from Phase 1 |
| **FR-4: Disaster recovery capability** | Aurora Global Database provides RPO < 1 second / RTO ~1 minute (data layer) with EU-only replication to eu-central-1; MediaLive dual-pipeline for live event redundancy; CloudFront serves from cache during origin disruptions; warm-standby DR in Phase 1 for the EC2 monolith |
| **FR-5: Deployment pipeline with reduced release risk** | AWS CodePipeline + CodeBuild + CodeDeploy blue/green deployed in Phase 1 — directly eliminates Sofia's "every deployment is a gamble"; Terraform IaC makes all infrastructure changes reproducible and reviewable via plan output |
| **NFR-1: EU data residency** | Four-layer control: (1) all stateful services in eu-west-1/eu-central-1 only; (2) KMS CMKs scoped to eu-west-1 rendering data cryptographically undecryptable outside the EEA; (3) Aurora Global Database replication restricted to eu-central-1; (4) CloudFront delivery plane serves only stateless encoded video — no PII at edge nodes |
| **NFR-2: Audit visibility and transparency** | CloudTrail organisation-trail delivering to eu-west-1 audit S3 bucket; Aurora audit log (parameter group); VPC Flow Logs; MediaLive event logs; CloudFront access logs; AWS Config continuous compliance rules — all configured in Phase 1 before any managed service is deployed |
| **NFR-3: Operational simplicity for a 12-person team** | ECS Fargate (not EKS) eliminates Kubernetes operational burden; ElastiCache Serverless eliminates cluster capacity planning; Aurora eliminates self-managed PostgreSQL ops; IaC introduced incrementally in Phase 1 with modular Terraform |
| **NFR-4: Cost reduction of at least 25%** | QVBR encoding (up to 30% CDN egress reduction); Aurora vs. self-managed PostgreSQL (ops savings); ElastiCache Serverless (no over-provisioning); Reserved Instances / Savings Plans for baseline compute; target achievable in steady state — [ASSUMPTION: unverifiable without baseline cost data; see Open Items] |
| **NFR-5: Encryption at rest and in transit** | KMS CMKs for Aurora, S3, Secrets Manager, ElastiCache; TLS 1.2+ enforced end-to-end; CloudFront HTTPS-only distributions |
| **NFR-6: Consistent access controls** | IAM least-privilege roles per service; VPC with private subnets; SCP at AWS Organisation level restricting all accounts to eu-west-1 and eu-central-1 only; AWS Config rules detect out-of-band changes |
| **NFR-7: Scalability for live streaming events** | MediaLive Standard channel (dual pipeline, dual AZ); CloudFront + Origin Shield scales to APAC demand without manual intervention; ECS Fargate auto-scales per extracted service independently; Aurora Global Database scales reads globally — [ASSUMPTION: exact capacity planning pending scale number confirmation from Sofia] |
| **Constraint: EU data residency hard limit** | Met by ADR-006 four-layer technical controls — policy alone is insufficient; controls are technically enforced and auditable. Existing AWS services (auth, analytics, portal) confirmed in eu-west-1 — no GDPR issue, no remediation required |
| **Constraint: 30% team capacity** | Strangler-fig delivers one component per phase; Phase 1 scoped to 3–4 FTE for 10–12 weeks; Fargate over EKS; incremental IaC adoption |
| **Constraint: No big-bang migration** | Strangler-fig pattern inherently phased; API Gateway proxy allows rollback per route; monolith stays live throughout |
| **Constraint: No IaC today** | Terraform introduced in Phase 1 with modular structure and S3 + DynamoDB remote state; team ramp estimated 4–6 weeks |
| **Constraint: Budget tight until Q4** | Phase 1 (~$40,000–$60,000) fundable from current budget; Phase 1 delivers visible wins before Q4 budget opens; Phases 2–5 structured to begin as Q4 budget becomes available |

## Architecture Artifacts

| Artifact | File | Status |
|----------|------|--------|
| Architecture Options | architecture-options.md | Complete |
| Reference Architectures | reference-architectures.md | Complete |
| Architecture Diagram | aurorastream-architecture.drawio | Complete |
| ADR-001: Migration Strategy | ADR-001-migration-strategy.md | Complete |
| ADR-002: Compute Strategy | ADR-002-compute-strategy.md | Complete |
| ADR-003: Database Choice | ADR-003-database-choice.md | Complete |
| ADR-004: Media Pipeline | ADR-004-media-pipeline.md | Complete |
| ADR-005: CDN and APAC Strategy | ADR-005-cdn-apac-strategy.md | Complete |
| ADR-006: Data Residency Controls | ADR-006-data-residency-controls.md | Complete |
| ADR-007: IaC Tooling | ADR-007-iac-tooling.md | Complete |
| Infrastructure as Code | terraform/ | Phase 1 complete |

## Proposed Approach

### High-Level Architecture

AuroraStream's new architecture is an AWS-native, EU-resident platform built using a strangler-fig pattern that replaces the on-premises Java monolith incrementally over five phases. The EU data plane (Aurora PostgreSQL Global Database in eu-west-1 primary / eu-central-1 DR, ElastiCache Serverless, S3 content origin) never replicates outside the EEA, satisfying Ravi's non-negotiable residency requirement through KMS single-region keys and IAM-enforced replication restrictions. The custom transcoding pipeline is replaced in Phase 2 by AWS Elemental MediaConvert (VOD) and MediaLive (live events, dual-pipeline), eliminating AuroraStream's primary cost unpredictability driver with QVBR encoding that reduces CDN egress by up to 30%. APAC latency is addressed by Amazon CloudFront with Origin Shield in ap-southeast-1, which serves only stateless encoded video segments — no PII ever reaches APAC infrastructure — providing the architectural separation that reconciles Elena's performance mandate with Ravi's residency requirement. Monolith services are extracted progressively in Phases 3–5 into ECS Fargate microservices fronted by an API Gateway proxy facade, with each service independently deployable via blue/green CodeDeploy and observable via AWS X-Ray distributed tracing.

### Migration Strategy

The migration follows five phases designed to deliver operational relief early and expand scope only as the team builds confidence:

| Phase | Scope | Duration | Key Milestone |
|-------|-------|----------|---------------|
| **Phase 1 — Foundations (90 days)** | Terraform IaC, CodePipeline + CodeBuild + CodeDeploy, CloudWatch + X-Ray observability, EC2 monolith lift-and-shift to eu-west-1, Aurora PostgreSQL migration via DMS, audit log delivery pipeline, SCP region restriction | 10–12 weeks | Stable CI/CD in production; "every deployment is a gamble" eliminated; CloudTrail active; Aurora encrypted — reportable to all three stakeholders before Q4 |
| **Phase 2 — Media Pipeline** | MediaConvert VOD (first), MediaLive + MediaPackage live (parallel-run then cutover), S3 content origin, CloudFront + Origin Shield APAC, AWS Budgets live-event alerts, AWS WAF (CloudFront + API Gateway) | 8–10 weeks | Custom transcoding eliminated; APAC latency improved; live event costs predictable; WAF active before Phase 3 public API |
| **Phase 3 — First Service Extractions** | API Gateway proxy facade; Transcoding API → Fargate (first); Content catalogue → Fargate; ECS cluster, ECR, SQS data synchronisation. Auth service extraction NOT required — auth is already in AWS. Integrate existing auth with API Gateway rather than re-extract. | 8–12 weeks | First microservices live; monolith surface area shrinking. Phase shortened vs. original estimate — auth already done. |
| **Phase 4 — Data Modernisation + DR** | Aurora Global Database eu-central-1 secondary; ElastiCache Serverless; DR runbook and first tabletop exercise; Aurora Serverless v2 evaluation | 8–10 weeks | DR capability confirmed; RPO < 1 second / RTO ~1 minute validated |
| **Phase 5 — Final Decomposition + Security Hardening** | Remaining monolith service extractions; monolith decommission; GuardDuty full tuning; Security Hub | 12–16 weeks | Monolith decommissioned; full security hardening |

**Phase 1 is the critical 90-day milestone.** It is the prerequisite for all subsequent phases, delivers the immediate operational relief that prevents Sofia's team burnout risk, produces the board-reportable wins Elena needs before Q4 budget opens, and establishes the audit trail Ravi requires before any managed service is deployed. Phase 1 is fundable from current budget without waiting for Q4.

### Key AWS Services

| Service | Purpose |
|---------|---------|
| **Amazon ECS Fargate** | Serverless container hosting for extracted microservices (Phases 3–5); no Kubernetes operational burden; auto-scales per service |
| **Amazon Aurora PostgreSQL (Global Database)** | Primary database; EU-only cross-region replication (eu-west-1 → eu-central-1); RPO < 1 second / RTO ~1 minute; replaces self-managed PostgreSQL |
| **Amazon ElastiCache Serverless** | Session and content cache; auto-scales without node sizing; replaces self-managed Redis |
| **AWS Elemental MediaConvert** | VOD transcoding with QVBR encoding; replaces custom transcoding pipeline; reduces CDN egress up to 30% |
| **AWS Elemental MediaLive** | Live event encoding; Standard channel (dual pipeline, dual AZ) for redundancy; input-hours billing for cost predictability |
| **AWS Elemental MediaPackage** | Adaptive bitrate packaging (HLS/DASH/CMAF); CDN Identifier-authenticated origin for CloudFront |
| **Amazon CloudFront** | Primary CDN; HTTPS-only; serves only stateless encoded video segments; signed URLs for content authorisation |
| **CloudFront Origin Shield (ap-southeast-1)** | APAC regional cache tier; collapses cross-region origin fetches; 56–67% p90 latency reduction expected |
| **Amazon API Gateway (regional)** | Strangler-fig proxy facade (Phase 3+); routes traffic to monolith or extracted Fargate services; regional (not edge-optimised) to keep request processing in EU |
| **AWS CodePipeline + CodeBuild + CodeDeploy** | CI/CD pipeline with blue/green deployments; eliminates manual deployment risk from Phase 1 |
| **Terraform (HashiCorp)** | IaC tooling; modular structure per concern; S3 + DynamoDB remote state in eu-west-1 |
| **Amazon S3** | Content storage (eu-west-1 primary, eu-central-1 EU-only replication); KMS CMK encrypted; bucket policies block public access |
| **AWS KMS (Customer Managed Keys)** | Single-region keys scoped to eu-west-1; encrypts Aurora, S3, Secrets Manager, ElastiCache; renders EU data undecryptable outside EEA |
| **AWS CloudTrail** | Organisation-wide audit trail; all API calls logged to eu-west-1 S3 audit bucket; satisfies Ravi's audit visibility requirement |
| **Amazon CloudWatch + AWS X-Ray** | Centralised log aggregation, metrics dashboards, and distributed tracing across all services |
| **AWS Config** | Continuous compliance monitoring (`restricted-regions`, `encrypted-volumes`, `s3-bucket-public-read-prohibited`, `kms-cmk-not-scheduled-for-deletion`); self-service compliance dashboard for Ravi |
| **AWS Budgets** | Spend alerts per MediaLive channel and CloudFront distribution at 80% / 100% thresholds; addresses Elena's "board hates surprises" mandate |
| **Amazon RDS Proxy** | Connection pooling and multiplexing between EC2/Fargate clients and Aurora; prevents connection exhaustion during Phase 3 dual-running; IAM authentication enforced; Phase 1 |
| **Amazon SQS** | Data synchronisation queue between monolith and extracted Fargate services during transition (Phases 3–4) |
| **Amazon ECR** | Container image registry for Fargate task definitions; integrated with CodePipeline |
| **AWS WAF** | Web ACL in front of CloudFront and API Gateway; managed rule groups; rate-based DDoS mitigation (Phase 2 — moved from Phase 5 per Gate 3 review) |
| **Amazon GuardDuty** | Threat detection across EU regions; findings to CloudWatch Events → SNS (basic level Phase 1, full tuning Phase 5) |
| **AWS Security Hub** | CIS Foundations Benchmark and AWS Foundational Security Best Practices; compliance posture dashboard for Ravi (Phase 5) |
| **AWS DMS** | Data migration from self-managed PostgreSQL to Aurora with minimal-downtime cutover |
| **AWS Direct Connect / Site-to-Site VPN** | Hybrid connectivity from on-premises to eu-west-1 during Phase 1 monolith lift-and-shift [ASSUMPTION: topology TBC — see Open Items] |

## Cost Estimate

[PLACEHOLDER — to be completed by cost-validator in Phase 3. Based on architecture-options.md estimates: Option B steady-state ~$6,650–$17,700/month. Phase 1 migration investment ~$120,000–$220,000 total (across all phases); Phase 1 alone estimated ~$40,000–$60,000 fundable from current budget. 25% cost reduction target achievable via QVBR encoding + Reserved Instances + managed service efficiency — unverifiable without customer cost baseline (BLOCKER-3 unresolved). Transition period (months 4–12) runs 15–25% above steady-state due to dual-running of monolith and Fargate services — Elena must be briefed on this as an expected transition cost.]

## Risks & Open Items

| Risk | Severity | Mitigation |
|------|----------|------------|
| **RTO/RPO targets unknown** — DR architecture sized on assumptions (Aurora Global Database: RPO < 1s / RTO ~1 min; EC2 monolith Phase 1: RTO ~2–4 hours). If actual RTO < 15 minutes, application-tier DR must be upgraded, increasing Phase 1 scope and cost materially | HIGH — BLOCKER | Resolve with Elena and Ravi before Gate 2B; ask separately for streaming platform vs. CMS targets |
| **Platform scale numbers not provided** — MediaLive channel sizing, CloudFront PoP count, Origin Shield placement, and all cost estimates are based on mid-market proxy assumptions. If peak concurrent streams exceed 500,000 or APAC traffic exceeds 40%, architecture must be revised | HIGH — BLOCKER | Request from Sofia: peak concurrent streams, APAC traffic %, content library size in TB |
| **On-premises vs. hybrid topology unconfirmed** — Phase 1 connectivity design (Direct Connect vs. Site-to-Site VPN), timeline, and sequencing depend on whether core components are truly on-prem or already partially in cloud | HIGH — BLOCKER | Resolve with Sofia and Elena in follow-up call before Phase 1 execution planning |
| **Current infrastructure cost baseline unknown** — 25% reduction target cannot be validated; Option B may not achieve the target in absolute dollar terms if current spend is lower than assumed | HIGH — BLOCKER | Request a ballpark monthly infrastructure spend range from Elena; even a $50K–$100K bracket enables modelling |
| **Data classification inventory not complete** — if personalised manifests or signed URL tokens contain PII, the "stateless edge" assumption in ADR-005/ADR-006 breaks, requiring architectural revision before Phase 2 CDN cutover | HIGH | Complete data classification inventory before Phase 2; include Ravi in data flow review |
| **Knowledge concentration in monolith** — 1–2 engineers likely hold most monolith knowledge; if unavailable during migration, phases stall (ADR-001) | MEDIUM | Document monolith service boundaries in Phase 1; pair new engineers with monolith owners on each extraction |
| **DRM and content licensing integration unknown** — if the custom pipeline has bespoke DRM integration (Widevine, PlayReady, FairPlay), MediaPackage DRM validation against current licence server endpoints must happen before Phase 2 cutover (ADR-004) | MEDIUM | Audit DRM integration in Phase 1 before Phase 2 timeline is committed |
| **Docker experience unconfirmed on team** — ECS Fargate assumes some Docker familiarity; if absent, Phase 3 requires a 2–3 week container basics ramp before service extraction begins (ADR-002) | MEDIUM | Verify with Sofia; add containerisation workshop to Phase 1 CI/CD foundation scope if needed |
| **Dual-running cost during transition** — running both EC2 monolith and Fargate services simultaneously (months 4–12) adds an estimated 15–25% to steady-state compute costs; Elena must be briefed to prevent a "surprise bill" moment (ADR-001) | MEDIUM | Brief Elena explicitly at Gate 2B; model transition-period costs once baseline is known |
| **IaC adoption velocity** — teams new to IaC frequently underestimate time to write and debug first modules; delays in Phase 1 IaC delay all subsequent phases (ADR-007) | MEDIUM | Dedicate 10–15% of Phase 1 capacity to IaC ramp; start with S3/IAM/VPC before stateful resources |
| **NIS2 Directive applicability unconfirmed** — AuroraStream may qualify as an "important entity" under NIS2; if in scope, additional security controls and incident reporting requirements apply beyond what is currently designed (ADR-006) | MEDIUM | Confirm NIS2 applicability with Ravi in follow-up call |
| **Terraform state drift** — manual Console changes during migration diverge Terraform state from actual infrastructure (ADR-007) | LOW | Establish no-console-changes policy from Phase 1; AWS Config to detect and alert on out-of-band changes |
| **Scope creep in service extraction** — teams new to microservices tend to over-engineer extracted services, delaying delivery (ADR-001) | LOW | Each extracted service must replicate monolith behaviour before adding new features; enforce via Phase 3 scope governance |

## Next Steps

1. Gate 2B — SA presents this architecture package to customer (Elena, Ravi, Sofia); collect revision requests and document decisions
2. Customer provides BLOCKER gap answers — RTO/RPO targets (Elena + Ravi), scale numbers (Sofia), cost baseline (Elena), on-prem vs. hybrid topology clarification (Sofia + Elena) — all four are required before Phase 1 execution planning can be finalised
3. Include Ravi as a design-phase reviewer (not a late-stage approver) — schedule a dedicated data flow review session covering ADR-005 and ADR-006 before Phase 2 begins; his prior incident makes any other approach a reliable blocker
4. Phase 3 — run all four validators in parallel: security review, scalability review, cost estimate (cost-validator), and CTO red-team challenge
5. Confirm Q4 timeline: calendar vs. fiscal year, and whether "by Q4" means architecture decided or deployed — this determines whether Phase 2 can begin before Q4 budget opens
6. TAM debrief before Gate 2B — capture any internal account intelligence (existing AWS contracts, EDP agreements, prior conversations) before presenting the package to the customer

## Open Items Before Finalising

The following BLOCKERs from gap-analysis.md remain unresolved. The architecture package must not be presented as final until each is resolved — it may be presented as a draft for Gate 2B input.

| Gap | Blocker ID | Impact on Architecture |
|-----|-----------|----------------------|
| **RTO/RPO targets not provided** | BLOCKER-1 | DR architecture cannot be validated; application-tier RTO in Phase 1 (~2–4 hours) may be unacceptable; if RTO < 15 minutes, Phase 1 scope and cost expand materially |
| **Peak concurrent streams, APAC traffic %, content library size not provided** | BLOCKER-2 | All infrastructure sizing is based on mid-market proxy assumptions; MediaLive channels, CloudFront PoP count, and Origin Shield placement cannot be finalised |
| **Current monthly infrastructure cost baseline not disclosed** | BLOCKER-3 | 25% reduction target is unmeasurable; Option B cost estimates are indicative only; ROI story for Elena is unvalidatable |
| **On-premises vs. hybrid topology unconfirmed** | BLOCKER-4 | Phase 1 connectivity (Direct Connect vs. VPN), timeline (Direct Connect provisioning adds 4–8 weeks), and migration sequencing depend on this; "lift-and-shift" framing may not apply to components already in cloud |
| **Data classification inventory not complete** | ADR-005 / ADR-006 | CloudFront "stateless edge" assumption is the foundation of the EU data residency architecture; if PII flows to CDN edge nodes, architecture must be revised before Phase 2 |
| **DRM integration audit not started** | ADR-004 | Phase 2 MediaPackage cutover may require DRM re-integration work not currently scoped; timeline at risk if discovered late |
| **Integration dependencies with billing and analytics unconfirmed** | IMPORTANT-3 | Service extraction sequencing in Phase 3 may need to be reordered; Elena agreed to provide this — follow up before Phase 3 planning |
