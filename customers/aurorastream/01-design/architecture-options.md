# Architecture Options: AuroraStream Entertainment

**Prepared:** 2026-05-19
**Phase:** 2 — Design (Task 1 of 6)
**Status:** Awaiting Gate 2A — human selection required before proceeding

> **Important note on open blockers:** Four BLOCKERs from Phase 1 remain unresolved (RTO/RPO, scale numbers, cost baseline, on-prem vs. hybrid topology). All cost figures below are bracketed with `[ASSUMPTION]`. Architecture sizing is indicative only. The recommendation in this document is conditional — the Open Questions section at the end explains how each blocker could shift the recommendation.

---

## Reference Architectures Used

The following AWS reference patterns inform all three options. Ravi's "no black-box services" requirement is satisfied by each: AWS Elemental, CloudFront, and RDS all expose CloudTrail audit logs, access logging, and data-flow visibility.

- **Live Streaming on AWS** (AWS Solutions Library): MediaLive → MediaPackage → CloudFront end-to-end pipeline. [Architecture overview](https://docs.aws.amazon.com/solutions/latest/live-streaming-on-aws/architecture-overview.html)
- **CloudFront Origin Shield for APAC**: Adds a regional caching tier between CloudFront edge nodes and EU-resident origin; p90 first-byte latency reductions of 56–67% reported for cross-region fetches. [AWS blog](https://aws.amazon.com/blogs/networking-and-content-delivery/using-cloudfront-origin-shield-to-protect-your-origin-in-a-multi-cdn-deployment/)
- **AWS EU Data Residency**: EU-region deployment (eu-west-1 / eu-central-1) with AWS KMS single-region keys ensures data does not leave the EEA. AWS European Sovereign Cloud (available January 2026) provides additional isolation for workloads requiring EU-resident operations staff. [AWS GDPR compliance](https://aws.amazon.com/compliance/eu-data-protection/)
- **AWS Resilient Live Streaming**: Dual-pipeline MediaLive configuration for redundancy during live events. [AWS blog](https://aws.amazon.com/blogs/media/part1-how-to-set-up-a-resilient-end-to-end-live-workflow/)

---

## Shared Architecture Principles (All Three Options)

The following are non-negotiable across all options, derived directly from discovery hard constraints:

1. **EU data residency enforced:** All stateful data (PostgreSQL, Redis, user PII, content metadata) resides exclusively in AWS EU regions (eu-west-1 or eu-central-1). No customer PII is replicated outside the EEA. CloudFront edge nodes deliver stateless content (encoded video segments) only — no PII flows to APAC edges.
2. **Audit visibility maintained:** All AWS services selected expose CloudTrail event logs, S3/CloudFront access logs, and service-level API audit trails. No service in these proposals is operationally opaque to Ravi's team.
3. **Phased delivery assumed:** [ASSUMPTION: Customer requires phased migration — verify explicit preference in follow-up call.] Big-bang migration is ruled out given 12-person team at ~30% capacity.
4. **IaC adoption included in all options:** Starting from zero, all options include a Phase 1 IaC foundation using Terraform (recommended for cross-provider flexibility; [VERIFY: preferred IaC tooling — no preference stated]).

---

## Option A — Conservative: EU Lift-and-Shift + CloudFront CDN Replacement

### Summary

Migrate the existing Java monolith and data layer to AWS EU region (eu-west-1 or eu-central-1) with minimal architectural change. Replace the existing CDN with CloudFront + Origin Shield to address APAC performance. Replace the custom transcoding pipeline with AWS Elemental MediaConvert (VOD) and MediaLive (live events). Establish a basic warm-standby DR in a second EU region. Introduce IaC (Terraform) and centralised observability as foundational improvements. The monolith remains a monolith — no decomposition.

**Architecture components:**
- Java monolith → EC2 (eu-west-1), Auto Scaling Group, Application Load Balancer
- PostgreSQL → Amazon RDS Multi-AZ (eu-west-1), warm standby replica in eu-central-1
- Redis → Amazon ElastiCache (eu-west-1)
- Custom transcoding → AWS Elemental MediaConvert (VOD) + MediaLive + MediaPackage (live)
- CDN → CloudFront with Origin Shield enabled in ap-southeast-1 (Singapore) for APAC
- S3 → Content storage in eu-west-1 with S3 Replication disabled for non-EU (stateless encoded segments served via CloudFront only)
- CI/CD → AWS CodePipeline + CodeBuild, replacing manual deployments
- IaC → Terraform, introduced in Phase 1
- Observability → Amazon CloudWatch + CloudWatch Logs Insights, replacing fragmented logging
- DR → RDS cross-region read replica (eu-central-1), S3 cross-region replication (EU-only), warm-standby EC2 AMIs
- Encryption → AWS KMS single-region keys (eu-west-1), TLS in transit

### Cost

[ASSUMPTION: Based on industry proxy for mid-market SVOD platform; no cost baseline provided by customer — verify against actual current spend to validate 25% reduction claim.]

| Component | Estimated Monthly Range |
|-----------|------------------------|
| EC2 (monolith, 3–5 instances, r6i.xlarge) | $600–$1,200 |
| RDS Multi-AZ (db.r6g.xlarge) + cross-region replica | $800–$1,400 |
| ElastiCache (cache.r6g.large, Multi-AZ) | $300–$500 |
| MediaConvert (VOD transcoding) | $500–$2,000 (volume-dependent) |
| MediaLive (live events, 2-pipeline, HD) | $2,000–$5,000 (event-days dependent) |
| CloudFront (CDN egress + Origin Shield) | $1,500–$4,000 (traffic-dependent) |
| CodePipeline / CodeBuild | $100–$300 |
| CloudWatch + logging | $200–$600 |
| S3 storage + data transfer | $300–$800 |
| **Total estimated monthly (steady state)** | **~$6,300–$15,800** |

[ASSUMPTION: Migration investment for Option A: $80,000–$150,000 (3–4 FTE months for lift-and-shift, IaC build, pipeline replacement, plus AWS Professional Services or SI partner support for MediaLive cutover).]

Cost predictability improvement: EC2 Reserved Instances (1-year) for baseline workload + Savings Plans reduce the compute component by ~30–40%. Live event spikes are managed through Auto Scaling caps and AWS Budgets alerts. This directly addresses Elena's "runaway cloud bill" concern for the first time.

### Timeline

| Phase | Activities | Duration |
|-------|-----------|---------|
| Phase 1 (Foundations) | IaC setup, CodePipeline, CloudWatch observability | 6–8 weeks |
| Phase 2 (Transcoding migration) | MediaConvert VOD replacement, MediaLive live pilot | 8–10 weeks |
| Phase 3 (Monolith lift-and-shift) | EC2 migration, RDS cutover, Redis → ElastiCache | 10–12 weeks |
| Phase 4 (CDN cutover) | CloudFront + Origin Shield replacing existing CDN | 4–6 weeks |
| Phase 5 (DR validation) | Warm-standby DR runbook and first tabletop exercise | 4–6 weeks |
| **Total to production-ready** | | **~32–42 weeks (8–10 months)** |

[ASSUMPTION: Timeline assumes 3–4 FTE equivalent from Sofia's team (30% of 12) plus 1–2 AWS or SI partner resources for the MediaLive cutover. Verify available capacity and BAU maintenance load.]

### Team Capability

| Dimension | Assessment |
|-----------|-----------|
| IaC (Terraform) | Zero experience today. Requires 4–6 week ramp. Manageable with AWS training credits and a structured learning path. |
| Java on EC2 | High familiarity — this is the existing stack. Lift-and-shift reduces relearning cost. |
| RDS / ElastiCache | Moderate adjustment from self-managed PostgreSQL/Redis. Schema compatibility maintained. |
| MediaLive / MediaConvert | Net-new skill. AWS offers free training and the open-source Live Streaming on AWS CloudFormation template reduces initial complexity. |
| CI/CD (CodePipeline) | Low-to-moderate learning curve; simpler than building from scratch. |
| **Gap** | IaC + MediaLive are the two meaningful new skills. Both are teachable within the migration timeline. No hires required for Option A. |

### Leadership Alignment

| Stakeholder | Reaction | Rationale |
|-------------|---------|-----------|
| Elena (CTO) | Likely supportive | Measurable CDN cost improvement, live-event cost controls, 25% reduction target achievable via Reserved Instances + QVBR encoding. Defensible ROI story. "Tight until Q4" timeline is achievable — Phase 1 deliverables in 6–8 weeks. |
| Ravi (CISO) | Supportive with conditions | EU data residency explicitly enforced. CloudTrail + KMS single-region keys satisfy audit requirements. CDN edge delivers only stateless segments — no PII. He will want Architecture Decision Records (ADRs) documenting the data flow explicitly before sign-off. |
| Sofia (Engineering Lead) | Most supportive of all three options | Minimal paradigm shift. Team works with familiar Java/PostgreSQL patterns. IaC introduced gradually. Operational relief delivered in Phase 1 (CI/CD, observability) before scope expands. Matches "30% capacity" constraint. |

### Technical Fit

| Dimension | Assessment |
|-----------|-----------|
| Scalability | Auto Scaling on EC2 handles moderate traffic spikes. For extreme live-event peaks (10x baseline), the monolith may require vertical scaling (larger EC2 instance types). [ASSUMPTION: acceptable for current scale — verify peak concurrent stream numbers.] |
| Reliability | RDS Multi-AZ eliminates single database failure. MediaLive dual-pipeline provides live-event redundancy. CloudFront serves from cache during brief origin failures. |
| Security / Compliance | KMS single-region keys, CloudTrail, VPC with private subnets, Security Groups, IAM roles per service. Satisfies GDPR data residency. TLS 1.2+ enforced. |
| Maintainability | Monolith remains a long-term liability. IaC and CI/CD improve deployment consistency significantly. Observability reduces MTTR. This option does not eliminate technical debt — it stabilises it. |
| DR | [ASSUMPTION: RTO ~2–4 hours, RPO ~15–30 minutes with warm-standby model — verify against customer-stated RTO/RPO targets once known. If RTO < 1 hour is required, Option A's warm-standby DR is insufficient and would need to be upgraded to active-active within EU (scope and cost increase materially).] |

### Vendor Lock-in

| Dimension | Assessment |
|-----------|-----------|
| AWS-specific services | MediaLive and MediaConvert are AWS-native with no direct open-source equivalent at equivalent scale. CloudFront can be supplemented or replaced by Akamai/Fastly if needed. EC2 workloads are portable. |
| Exit strategy | Java monolith on EC2 can be migrated to another cloud or returned on-prem. RDS PostgreSQL is standard-compatible. Moderate lock-in, primarily on the media pipeline. |
| Ravi's "no black-box" test | Pass: CloudTrail, S3 access logs, MediaLive event logs, CloudFront access logs all provide full audit visibility. |

---

## Option B — Balanced: Strangler-Fig Modernisation with Managed Media Stack (Recommended)

### Summary

Implement the same EU-resident foundation as Option A, but use a strangler-fig pattern to gradually decompose the monolith into a set of purpose-built managed services over 12–18 months. Priority decomposition targets: transcoding pipeline first (highest pain, lowest coupling), then content delivery and catalogue APIs, then authentication and user management. The core data layer (PostgreSQL, Redis) migrates to fully managed AWS services early. CI/CD, IaC, and observability are delivered in the first 90 days as the operational relief foundation. Introduces AWS Fargate (serverless containers) to avoid requiring Kubernetes operational expertise on a capacity-constrained team.

**Architecture components:**
- Java monolith → Initial EC2 lift-and-shift (Phase 1), then strangler-fig to ECS Fargate services (Phases 2–4)
- PostgreSQL → Amazon Aurora PostgreSQL (eu-west-1), Global Database for EU-only cross-region DR
- Redis → Amazon ElastiCache Serverless (eu-west-1), auto-scales without capacity planning
- Transcoding → AWS Elemental MediaConvert (VOD) + MediaLive + MediaPackage (live) — extracted in Phase 2
- CDN → CloudFront + Origin Shield (ap-southeast-1) for APAC; signed URLs for content authorization
- Content API → AWS API Gateway + Lambda (stateless, APAC-cacheable), backed by Aurora in EU
- Storage → S3 (eu-west-1) with Lifecycle policies; CloudFront distributions serve encoded segments globally
- CI/CD → AWS CodePipeline + CodeBuild + ECR, progressive deployment (blue/green via CodeDeploy)
- IaC → Terraform modules per service, built incrementally
- Observability → Amazon CloudWatch + AWS X-Ray for distributed tracing + CloudWatch Logs Insights
- DR → Aurora Global Database (EU multi-region: eu-west-1 primary, eu-central-1 secondary), RPO < 1 second, RTO ~1 minute for data layer; CloudFront serves cached content during origin failover

### Cost

[ASSUMPTION: Based on industry proxy for mid-market SVOD; no customer baseline provided. Option B costs more than Option A during the transition period (dual-running) but lower steady-state after full migration due to managed service efficiency.]

| Component | Estimated Monthly Range |
|-----------|------------------------|
| ECS Fargate (migrated services) | $400–$1,200 (scales with service count and load) |
| Aurora PostgreSQL Global Database | $1,200–$2,500 |
| ElastiCache Serverless | $200–$600 |
| MediaConvert + MediaLive + MediaPackage | $2,500–$7,000 (live-event volume-dependent) |
| CloudFront + Origin Shield | $1,500–$4,000 |
| API Gateway + Lambda | $100–$400 |
| CodePipeline / CodeBuild / ECR | $150–$400 |
| CloudWatch + X-Ray | $300–$700 |
| S3 + data transfer | $300–$900 |
| **Total estimated monthly (steady state)** | **~$6,650–$17,700** |

[ASSUMPTION: Transition period (months 4–12) will run 15–25% higher than steady state due to dual-running old and new components — budget for this overlap. Migration investment: $120,000–$220,000 (higher than Option A due to refactoring work, but lower than Option C's full rebuild).]

[ASSUMPTION: 25% cost reduction target is achievable in steady state through: QVBR encoding (up to 30% CDN egress reduction), Aurora vs. self-managed PostgreSQL (licensing/ops savings), ElastiCache Serverless (no over-provisioning), and Savings Plans for baseline compute. Verify against actual baseline when provided.]

### Timeline

| Phase | Activities | Duration |
|-------|-----------|---------|
| Phase 1 (Foundations — 90 days) | IaC, CodePipeline, CloudWatch + X-Ray, EC2 monolith stabilisation, RDS cutover | 10–12 weeks |
| Phase 2 (Media pipeline extraction) | MediaConvert VOD + MediaLive live cutover; S3 content origin | 8–10 weeks |
| Phase 3 (Core services decomposition) | Content API → Fargate; auth service extraction; CDN cutover to CloudFront | 10–14 weeks |
| Phase 4 (Data modernisation + DR) | Aurora Global Database migration; Aurora Serverless v2 for variable workloads; DR testing | 8–10 weeks |
| Phase 5 (Remaining monolith decomposition) | Remaining services per dependency map; monolith decommission plan | 12–16 weeks |
| **Total to production-ready (core)** | Phases 1–3 deliver 80% of value | **~28–36 weeks (7–9 months)** |
| **Total to full modernisation** | All five phases | **~48–62 weeks (12–16 months)** |

[ASSUMPTION: Timeline assumes 3–4 FTE from Sofia's team sustained across all phases, plus 1–2 external resources (AWS or SI partner) for MediaLive and Aurora migrations. 90-day Phase 1 is intentionally scoped to deliver operational relief before expanding scope.]

### Team Capability

| Dimension | Assessment |
|-----------|-----------|
| IaC (Terraform) | Zero today. Phase 1 introduces gradually. Incremental module pattern reduces complexity per sprint. |
| ECS Fargate | No Kubernetes required. Fargate abstracts container orchestration. Teams familiar with Docker can onboard in 2–4 weeks. [ASSUMPTION: Docker experience exists — verify with Sofia.] |
| Aurora PostgreSQL | Schema-compatible with PostgreSQL. Migration tool (DMS) handles data migration. Low learning curve for the DBA team. |
| MediaLive / MediaConvert | Net-new skill; same as Option A. AWS training + open-source reference template available. |
| API Gateway + Lambda | New for some teams. Low operational overhead once deployed. |
| **Gap** | IaC, Fargate containers, and Lambda are the three meaningful new skills. All teachable. Estimated 10–15% of Phase 1 effort goes to team upskilling. |

### Leadership Alignment

| Stakeholder | Reaction | Rationale |
|-------------|---------|-----------|
| Elena (CTO) | Strong support | Phase 1 delivers observable wins (stable CI/CD, cost controls, observability) within 90 days — "before Q4" timeline means she can show the board progress before budget opens. QVBR encoding and CloudFront replacing legacy CDN produce measurable cost reduction early. Phased structure gives ROI checkpoints at each phase. Strangler-fig allows the team to demonstrate velocity without requiring a big-bang commitment. |
| Ravi (CISO) | Supportive with specific asks | EU data residency enforced from day one. Aurora Global Database replicates within EU only (eu-west-1 → eu-central-1). CloudFront signed URLs for content with geo-restriction. KMS single-region keys throughout. X-Ray + CloudTrail provide end-to-end data flow visibility. Ravi should be brought in as a design-phase reviewer (consistent with his stated requirement) — not treated as a late-stage approver. |
| Sofia (Engineering Lead) | Supportive, cautiously | Phase 1 operational relief (CI/CD, observability) addresses her "every deployment is a gamble" concern immediately. Fargate over EKS means no Kubernetes ops burden. Strangler-fig means the team builds new services and decommissions old code incrementally, rather than running two full stacks in parallel indefinitely. The 90-day Phase 1 scope is achievable within the ~30% capacity constraint. |

### Technical Fit

| Dimension | Assessment |
|-----------|-----------|
| Scalability | Aurora Global Database scales reads globally. Fargate tasks scale independently per service. MediaLive handles live event load with dual-pipeline redundancy. CloudFront + Origin Shield addresses APAC latency. This architecture can scale to multi-million concurrent streams with modest architectural changes. |
| Reliability | Aurora RPO < 1 second in EU multi-region. MediaLive dual-pipeline. CloudFront serves from cache during origin disruptions. Fargate tasks auto-restart. Far superior to Option A for reliability. |
| Security / Compliance | All data stays in EU (Aurora Global Database EU-only replication). KMS CMKs with single-region scope. WAF in front of CloudFront and API Gateway. GuardDuty + Security Hub for threat detection. CloudTrail organisation-wide. This is the most audit-ready option without requiring a dedicated security engineering effort. |
| Maintainability | Incremental decomposition removes technical debt progressively. Each extracted service is independently deployable. Observability via X-Ray enables distributed tracing across services. |
| DR | [ASSUMPTION: Aurora Global Database achieves RPO < 1 second, RTO ~1 minute for failover within EU. For the streaming platform, CloudFront + MediaPackage provide content-layer resilience. If RTO requirement is < 15 minutes, this option meets it. Verify RTO/RPO targets.] |

### Vendor Lock-in

| Dimension | Assessment |
|-----------|-----------|
| AWS-specific services | Aurora, ECS Fargate, MediaLive, CloudFront — all AWS-native. Aurora is PostgreSQL-compatible (portable schema, some AWS-specific features). Fargate workloads are portable to GCP Cloud Run or Azure Container Instances with moderate effort. |
| Exit strategy | Higher than Option A due to Aurora and Fargate adoption, but not irrecoverable. The content API layer (Lambda/API Gateway) is the most portable — Lambda functions can be containerised and deployed elsewhere. |
| Ravi's "no black-box" test | Pass: CloudTrail, Aurora audit logs, CloudFront access logs, X-Ray service maps, VPC Flow Logs, AWS Config for compliance drift detection — all available and documentable. |

---

## Option C — Progressive: Cloud-Native Target State (EKS + Event-Driven Architecture)

### Summary

Design and build a cloud-native, event-driven platform from scratch using EKS (Kubernetes), EventBridge, and a microservices architecture. The monolith is decomposed into bounded-context microservices. Content delivery uses a multi-CDN strategy (CloudFront primary, supplemented by a secondary CDN for APAC resilience). AWS Elemental replaces custom transcoding entirely. DynamoDB handles metadata at scale. The data plane (EU-resident) is architecturally separated from the delivery plane (global stateless edge). This is the highest-value long-term architecture but requires 18–24 months and skills the team does not currently have.

**Architecture components:**
- Monolith → EKS microservices (Kubernetes, Helm, ArgoCD for GitOps)
- PostgreSQL → Aurora PostgreSQL (transactional) + DynamoDB (content metadata, high-volume reads)
- Redis → Amazon MemoryDB for Redis (durable, cluster mode)
- Transcoding → AWS Elemental MediaConvert + MediaLive + MediaPackage + AWS Elemental MediaTailor (SSAI ad insertion if needed)
- CDN → CloudFront primary + secondary CDN partner (APAC resilience, multi-CDN failover)
- Event-driven backbone → Amazon EventBridge + SNS/SQS for service-to-service communication
- Storage → S3 with intelligent tiering, content archival via S3 Glacier
- CI/CD → GitOps pipeline: GitHub Actions → ECR → ArgoCD → EKS, canary deployments
- IaC → Terraform + AWS CDK (CDK for complex EKS constructs, Terraform for networking and stateful resources)
- Observability → Amazon Managed Grafana + Amazon Managed Service for Prometheus + AWS X-Ray + CloudWatch
- DR → Active-active EU multi-region (eu-west-1 + eu-central-1) with Route 53 health-check failover; Aurora Global Database; S3 Cross-Region Replication (EU-only)

### Cost

[ASSUMPTION: Substantially higher than Options A and B, especially during migration. The steady-state efficiency gains (QVBR, autoscaling, DynamoDB on-demand) partially offset the architectural complexity premium.]

| Component | Estimated Monthly Range |
|-----------|------------------------|
| EKS (managed control plane + EC2 worker nodes) | $1,500–$4,000 (node count dependent) |
| Aurora PostgreSQL Global Database | $1,200–$2,500 |
| DynamoDB (content metadata) | $500–$1,500 (on-demand) |
| MemoryDB for Redis | $400–$900 |
| MediaConvert + MediaLive + MediaPackage + MediaTailor | $3,000–$8,000 |
| CloudFront + secondary CDN | $2,000–$6,000 |
| EventBridge + SNS/SQS | $100–$300 |
| Managed Grafana + Managed Prometheus | $400–$900 |
| S3 + Glacier + data transfer | $400–$1,000 |
| **Total estimated monthly (steady state)** | **~$9,500–$25,100** |

[ASSUMPTION: Migration investment for Option C: $350,000–$600,000+ (12–18 month duration requires sustained 4–6 FTE equivalent, likely including 2–3 external hires or an SI partner engagement for EKS and GitOps setup). This is well beyond Elena's stated "tight until Q4" budget signal. Option C is unlikely to be fundable in the current budget cycle unless a Q4 2026 budget opening provides significant capital. [VERIFY: actual budget envelope.]]

### Timeline

| Phase | Activities | Duration |
|-------|-----------|---------|
| Phase 0 (Skills + foundation) | EKS training, GitOps pipeline, IaC foundations, platform team formation | 10–14 weeks |
| Phase 1 (Core infrastructure) | EKS cluster, VPC architecture, service mesh, observability stack | 8–12 weeks |
| Phase 2 (Media pipeline) | MediaLive + MediaConvert + MediaPackage cutover | 8–10 weeks |
| Phase 3 (First microservices) | Content catalogue, auth service, streaming API extracted from monolith | 12–16 weeks |
| Phase 4 (Data modernisation) | DynamoDB for metadata, Aurora migration, MemoryDB | 8–10 weeks |
| Phase 5 (Remaining decomposition + DR) | Remaining services, active-active DR, multi-CDN | 12–16 weeks |
| **Total to production-ready** | | **~58–78 weeks (15–20 months)** |

[ASSUMPTION: This timeline assumes the team grows by 2–3 engineers with Kubernetes/DevOps expertise — the 12-person team at 30% capacity cannot deliver this alone. Without hiring, stretch this timeline by 6–9 months.]

### Team Capability

| Dimension | Assessment |
|-----------|-----------|
| Kubernetes (EKS) | No experience today. Kubernetes has a steep operational learning curve — typically 6–9 months before a team is confident managing production EKS clusters without specialist support. On a 12-person team, this is a high-risk skill gap. |
| GitOps (ArgoCD) | No experience today. Requires IaC experience as a prerequisite. |
| DynamoDB | No experience today. Data modelling for DynamoDB is fundamentally different from relational design — requires significant upfront investment in data access pattern analysis. |
| EventBridge/SNS/SQS | Moderate complexity. Teachable, but introduces eventual consistency design patterns the team has not worked with. |
| Multi-CDN management | Operationally complex — cache purge coordination, health-check failover, origin routing. Requires dedicated expertise. |
| **Gap summary** | EKS, GitOps, DynamoDB, and event-driven architecture represent four simultaneous paradigm shifts for a team with zero IaC experience. **This is a Sofia veto unless hiring is part of the plan.** The team would need to grow or contract significant external support to deliver this within a reasonable timeline. |

### Leadership Alignment

| Stakeholder | Reaction | Rationale |
|-------------|---------|-----------|
| Elena (CTO) | Likely resistant in current budget cycle | Option C's migration investment ($350K–$600K+) is inconsistent with "budget is tight until Q4." Phase 0 alone (skills + foundation) produces no customer-facing value — no ROI story before Q4 budget opens. Long-term cost efficiency is real but the payback period extends beyond 24 months. |
| Ravi (CISO) | Cautiously supportive on compliance | Active-active EU multi-region + Aurora Global Database + KMS CMKs is the most compliance-robust option. DynamoDB is EU-resident. However, the complexity of a microservices architecture increases the audit surface — more services, more data flows, more SCCs to review. Ravi will want each service's data flow documented, which multiplies his compliance review workload. |
| Sofia (Engineering Lead) | Most likely to resist | "We can't take on a migration that doubles our workload" — Option C does exactly that. EKS operations, GitOps, DynamoDB schema redesign, and event-driven architecture simultaneously on a 12-person team at 30% capacity is not deliverable. Without explicit headcount additions and a multi-year commitment, Sofia's assessment will be that this plan sets her team up to fail. |

### Technical Fit

| Dimension | Assessment |
|-----------|-----------|
| Scalability | Best-in-class. EKS auto-scales per microservice independently. DynamoDB provides single-digit millisecond reads at any scale. Multi-CDN with APAC optimisation. This architecture can support tens of millions of concurrent streams. |
| Reliability | Active-active EU multi-region with Route 53 health checks and Aurora Global Database achieves the highest RTO/RPO targets (RTO seconds, RPO < 1 second). |
| Security / Compliance | Most comprehensive: service mesh mTLS, OPA policies for Kubernetes, per-service IAM roles via IRSA, PrivateLink for all service endpoints. Maximum audit surface also means maximum compliance documentation burden. |
| Maintainability | Highest long-term maintainability — each microservice independently deployable, observable, and replaceable. Highest short-term complexity cost. |
| DR | [ASSUMPTION: Active-active EU design achieves RTO seconds and RPO < 1 second — the best achievable. If RTO/RPO targets are aggressive (< 5 minutes), only Option C meets them without significant compromise. Verify RTO/RPO targets.] |

### Vendor Lock-in

| Dimension | Assessment |
|-----------|-----------|
| AWS-specific services | EKS itself is portable Kubernetes. DynamoDB is AWS-specific (compatible API available via DynamoDB Local and some third-party implementations, but not a clean exit). EventBridge is AWS-native. MediaLive has no cloud-portable equivalent. |
| Exit strategy | EKS workloads are portable. DynamoDB is the primary lock-in point — migrating away from DynamoDB requires significant application-layer changes. Most lock-in risk of the three options. |
| Ravi's "no black-box" test | Pass with conditions: EKS control plane logs, CloudTrail, VPC Flow Logs, service mesh telemetry, and X-Ray provide full visibility. The event-driven backbone (EventBridge) exposes CloudTrail events for all rule invocations. Well-documented but requires deliberate setup to produce audit-ready artifacts. |

---

## Stakeholder Impact Table

| Option | Elena (CTO) | Ravi (CISO) | Sofia (Engineering Lead) |
|--------|------------|-------------|--------------------------|
| **Option A — Conservative** | Moderate support. Clear cost controls and CDN improvement within Q4 budget signal. Limited modernisation story for the board. | Support with ADR documentation requirement. Data residency satisfied. Audit trail straightforward. "No black-box" test passes cleanly. | Highest support. Familiar stack, gradual IaC adoption, Phase 1 operational relief. Matches 30% capacity constraint. |
| **Option B — Balanced** | Strong support. Phased wins every 90 days with measurable cost reductions. Best ROI narrative. Strangler-fig gives board-visible velocity. | Supportive if included as design-phase reviewer (his stated requirement). Aurora Global Database EU-only replication, X-Ray + CloudTrail, KMS CMKs satisfy compliance. ADRs needed per data flow. | Cautiously supportive. Phase 1 delivers operational relief first. Fargate avoids Kubernetes burden. Incremental scope is consistent with capacity. |
| **Option C — Progressive** | Likely resistant. $350K–$600K+ migration investment conflicts with "tight until Q4." No early ROI. Payback period > 24 months. | Cautiously supportive on compliance depth. Concerned about audit surface expansion (more services = more data flows to document and certify). | High resistance. Four simultaneous paradigm shifts (EKS, GitOps, DynamoDB, event-driven) on a capacity-constrained team without headcount additions is not deliverable. Likely veto. |

---

## SA Recommendation

**Recommended option: Option B — Balanced (Strangler-Fig Modernisation)**

Recommend Option B. Elena's "budget is tight until Q4" signal demands visible wins before October 2026, and Option B's explicit 90-day Phase 1 — delivering CI/CD stability (ending what Sofia called "every deployment is a gamble"), centralised observability, and IaC foundations — produces measurable, board-reportable results within that window, while Options A and C do not: A stabilises without modernising, giving Elena no compelling ROI narrative, and C's migration investment of $350K–$600K+ with no Phase 0 customer-facing output is indefensible under current budget constraints. Ravi's hard requirement — "no customer data leaves the EU without explicit controls" — is satisfied from day one in Option B through Aurora Global Database EU-only replication (eu-west-1 → eu-central-1), KMS single-region keys that render EU data undecryptable outside the EEA, and a CloudFront delivery plane that serves only stateless encoded segments at APAC edges with no PII in flight; critically, he must be included as a design-phase reviewer rather than a late-stage approver, because his prior incident has made any other approach a reliable blocker. Sofia's constraint — 12 engineers, ~30% available, zero IaC experience — rules out Option C's four simultaneous paradigm shifts (EKS, GitOps, DynamoDB, event-driven architecture) without explicit headcount additions, and makes Option A's pure lift-and-shift a wasted opportunity since it deposits the same brittle monolith in a new location; Option B's strangler-fig with Fargate (not EKS) matches the team's actual delivery envelope, introduces IaC and containers incrementally, and creates the operational headroom in Phase 1 that makes every subsequent phase deliverable rather than heroic.

---

## Open Questions Before Proceeding

The following unresolved BLOCKER gaps from Phase 1 could change this recommendation. The SA and principal agent must resolve these before commissioning the full architecture package (diagram, ADRs, IaC) at Gate 2A.

### 1. RTO/RPO Targets [BLOCKER — changes Option A viability]

Option A's warm-standby DR achieves approximately RTO 2–4 hours / RPO 15–30 minutes. Option B's Aurora Global Database achieves approximately RTO < 1 minute / RPO < 1 second. Option C's active-active achieves RTO seconds.

**If RTO < 1 hour is required:** Option A is eliminated; Option B becomes the minimum viable option.
**If RTO < 15 minutes is required:** Option B's DR for the application tier (EC2 → Fargate) needs to be extended to active-active within EU, which increases cost and complexity. Option C may become necessary.
**If RTO 4–8 hours is acceptable:** Option A becomes more viable and cost-competitive.

[VERIFY: RTO and RPO targets from Elena and Ravi — separately for the streaming platform and the CMS, as tolerances will likely differ.]

### 2. Platform Scale Numbers [BLOCKER — changes CDN and transcoding architecture]

APAC delivery via CloudFront + Origin Shield is the right architectural pattern at any scale. However, the number of CloudFront edge points of presence, Origin Shield placement, and MediaLive channel capacity are all scale-dependent.

**If peak concurrent streams > 500,000:** Option B's architecture is valid but MediaLive channel sizing and CloudFront distribution configuration need explicit capacity planning.
**If APAC traffic > 40% of total:** A dedicated APAC Origin Shield node (ap-northeast-1 for Japan/Korea or ap-southeast-1 for Southeast Asia) is warranted over a single Singapore node.
**If content library > 100 TB:** S3 Intelligent-Tiering and MediaConvert parallelisation strategy needs explicit design.

[VERIFY: Peak concurrent streams, APAC traffic share, content library size — requested from Sofia/Elena in discovery follow-up.]

### 3. Current Infrastructure Cost Baseline [BLOCKER — validates 25% reduction target]

The 25% cost reduction target cited by Elena is currently unverifiable. All monthly cost ranges above are `[ASSUMPTION]` based on industry proxy at mid-market scale.

**If current monthly spend is < $30,000:** Option B steady-state may not achieve 25% savings in absolute terms (though unit economics improve). Option A may be more cost-efficient.
**If current monthly spend is > $100,000:** All three options produce meaningful cost reduction. The 25% target is comfortably achievable in Option B through Reserved Instances, QVBR encoding, and managed service efficiency.

[VERIFY: Current monthly infrastructure cost range from Elena — does not need to be exact. Even a $50K–$100K bracket enables architecture cost modelling.]

### 4. On-Premises vs. Cloud Topology [BLOCKER — determines migration sequencing]

Sofia described systems as "on-prem" but Elena's cloud bill reference during live events suggests at minimum a hybrid arrangement — likely CDN and/or transcoding already in cloud while the core monolith is on-prem.

**If fully on-prem (data centre hosted):** Migration sequencing starts with network connectivity (Direct Connect or VPN), then data layer migration, then application tier. Timeline extends by 4–6 weeks.
**If hybrid (core on-prem, CDN/transcoding already cloud):** Phase 1 scope is simplified — the cloud-side components can be migrated first. The on-prem monolith migration becomes the critical path.
**If more cloud than Sofia implied:** Architecture assumptions may need significant revision — the "lift-and-shift" framing may not apply to components already in the cloud.

[VERIFY: Sofia to confirm which components run in a data centre vs. in a cloud provider. Elena to confirm what the cloud bill covers.]

### 5. Budget Envelope [Changes Option B vs. Option C viability at scale]

No dollar figure was provided. "Tight until Q4" is a timeline signal, not a budget ceiling.

**If Q4 budget opening is > $500,000:** Option C becomes fundable. It would remain the right choice only if headcount expansion is also approved.
**If Q4 budget opening is < $200,000:** Option B's phased approach fits the budget envelope with Phase 1 ($40,000–$60,000) fundable from current budget, Phases 2–5 funded from Q4 onwards.
**If no Q4 opening materialises:** Option A becomes the only viable option.

[VERIFY: Calendar vs. fiscal Q4. Amount of budget opening. Whether decision or deployment is needed by Q4.]

---

*Document prepared by SA Design Agent. Gate 2A — human review required before proceeding to diagram, ADRs, or IaC.*

*Sources consulted:*
- *[Architecture overview — Live Streaming on AWS](https://docs.aws.amazon.com/solutions/latest/live-streaming-on-aws/architecture-overview.html)*
- *[Build a resilient cross-region live streaming architecture on AWS](https://aws.amazon.com/blogs/media/part1-how-to-set-up-a-resilient-end-to-end-live-workflow/)*
- *[Using CloudFront Origin Shield to protect your origin in a multi-CDN deployment](https://aws.amazon.com/blogs/networking-and-content-delivery/using-cloudfront-origin-shield-to-protect-your-origin-in-a-multi-cdn-deployment/)*
- *[Amazon CloudFront for Media — Best Practices for Streaming Media Delivery](https://d1.awsstatic.com/whitepapers/amazon-cloudfront-for-media.pdf)*
- *[AWS GDPR EU Data Protection](https://aws.amazon.com/compliance/eu-data-protection/)*
- *[AWS European Sovereign Cloud FAQ](https://aws.amazon.com/compliance/europe-digital-sovereignty/faq/)*
- *[Navigating GDPR Compliance on AWS](https://docs.aws.amazon.com/pdfs/whitepapers/latest/navigating-gdpr-compliance/navigating-gdpr-compliance.pdf)*
- *[CloudFront Origin Shield documentation](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/origin-shield.html)*
