# Reference Architectures: AuroraStream Entertainment
**Selected option:** Option B — Balanced: Strangler-Fig Modernisation
**Prepared:** 2026-05-19

---

> **How to read this document.** Each section documents the canonical AWS reference pattern as published, then shows the *delta* — what must change, be added, or be constrained for AuroraStream's specific situation. This is not a copy of Option B from `architecture-options.md`; that document already defines the target architecture. This document explains *why* each pattern requires adaptation and *what* the adaptation is, grounded in discovery findings.

---

## AWS Reference Architecture: Live Streaming on AWS

- **Source:** [Architecture overview — Live Streaming on AWS](https://docs.aws.amazon.com/solutions/latest/live-streaming-on-aws/architecture-overview.html) | [GitHub (aws-solutions-library-samples)](https://github.com/aws-solutions-library-samples/live-streaming-on-aws)
- **Status note:** The Live Streaming on AWS solution migrated to AWS Guidance format on 2026-03-05. Existing CloudFormation deployments continue to run; new implementations should reference the GitHub repo directly. The solution is no longer presented as a turnkey managed offering — it is now a CDK-generated reference implementation.

### Canonical pattern summary

The published pattern is a single-region, event-driven live streaming pipeline deployed via CloudFormation (CDK-generated):

1. **MediaLive** ingests two redundant input feeds (RTP, RTMP, HLS, or MediaConnect) and transcodes into adaptive bitrate (ABR) HLS. Standard channels create two encoding pipelines, one per AZ, providing intra-region redundancy.
2. **MediaPackage** ingests MediaLive ABR output and packages into HLS, DASH, and CMAF for three custom endpoints. MediaPackage acts as the origin server.
3. **CloudFront** is configured with MediaPackage endpoints as origin, using a CDN Identifier custom header (stored in Secrets Manager) to authenticate MediaPackage requests — preventing direct origin bypass.
4. **S3** hosts a static HTML preview player; CloudFront restricts direct bucket access via origin access identity.
5. **CloudTrail** and service-level logs (MediaLive event logs, MediaPackage access logs, CloudFront access logs) provide the full audit trail.
6. The entire stack is deployed into a single AWS Region.

**Key design choices in the canonical pattern:**
- No signed URL content authorisation (the reference uses CDN Identifier at the origin, not per-viewer signed URLs)
- No multi-region failover in the baseline template
- No APAC-specific delivery optimisation (Origin Shield not included)
- VOD (MediaConvert) is a separate solution, not part of this template
- No IaC management pipeline (the template is a one-shot deployment)

### Adaptations required for AuroraStream

**Scale:**
[ASSUMPTION: Peak concurrent streams, APAC traffic share, and content library size are unresolved BLOCKERs from Phase 1. All sizing below is indicative only — verify against actuals before Phase 2 execution.]

- The canonical template provisions MediaLive with one of three fixed encoding profiles (1080p through 270p / 288p). AuroraStream's live events will need a custom encoding profile selection based on actual peak bitrate and viewer device mix, which is unknown.
- [ASSUMPTION: If APAC traffic exceeds 30% of total — plausible for a global platform — a single Singapore Origin Shield node (ap-southeast-1) is a reasonable starting placement, but Japan/Korea traffic patterns may warrant ap-northeast-1 as an additional or alternative node. Verify with platform analytics once available.]
- [ASSUMPTION: If peak concurrent streams exceed 500,000, MediaLive channel configuration and MediaPackage origin capacity need explicit pre-provisioning validation. AWS Elemental pre-warm requests are advisable before major live events at that scale.]
- The canonical pattern does not include CloudFront Origin Shield. AuroraStream's APAC latency mandate (Elena: "APAC users complain the most") requires Origin Shield enabled in at least one APAC POP, adding a regional caching tier between CloudFront edge nodes and the EU MediaPackage origin. Expected first-byte latency reduction for cross-region fetches: 56–67% (AWS-reported).

**Compliance:**
- The canonical pattern is region-agnostic and deploys into whichever region is selected at stack launch. AuroraStream requires deployment exclusively in eu-west-1 (primary) with eu-central-1 as DR region, with no data flowing to non-EEA regions except stateless encoded video segments via CloudFront edge nodes.
- PII distinction is critical: CloudFront edge nodes deliver only encoded video segment files — no user PII, no authentication tokens, no content metadata. This is the key architectural boundary that satisfies Ravi's EU data residency requirement for the delivery tier. This boundary must be documented explicitly in an ADR for Ravi's review.
- CDN Identifier in Secrets Manager must use a KMS customer-managed key (CMK) scoped to eu-west-1 only. The canonical template uses AWS-managed keys — this must be overridden.
- CloudTrail, MediaLive event logs, MediaPackage access logs, and CloudFront access logs must all be configured and accessible to Ravi's team. The canonical template enables CloudTrail but does not configure log delivery to a customer-controlled SIEM or audit bucket. AuroraStream needs logs shipped to a designated S3 bucket in eu-west-1 with a bucket policy preventing replication outside EU.
- Ravi's explicit requirement: "no black-box services." MediaLive, MediaPackage, and CloudFront each expose full audit logging — this requirement is satisfied, but the log delivery pipeline must be built explicitly in Phase 2, not left as default console output.

**Team:**
- The canonical CloudFormation/CDK template is a one-shot deployment with no CI/CD pipeline integration. Sofia's team has zero IaC experience today. The Phase 1 goal is to establish Terraform-managed infrastructure before any media service is deployed. The CloudFormation reference template should be translated into Terraform resources (or wrapped via CDK-Terraform) so that the media stack is under the same IaC toolchain as the rest of the platform — avoiding a split-stack management model.
- MediaLive and MediaPackage are net-new skills for the team. AWS offers self-paced training (AWS Skill Builder: Media Services) and the GitHub reference implementation significantly reduces initial complexity. Budget approximately 2 weeks of team onboarding for these services in Phase 2.
- [ASSUMPTION: Docker experience exists on the team — verify with Sofia before Phase 3 container extraction work.]

**Cost:**
- The canonical template does not include Reserved Capacity for MediaLive. MediaLive supports monthly Reserved Capacity pricing that reduces costs for predictable live event schedules by approximately 20–30% vs. on-demand channel hours. Elena's cost predictability requirement makes Reserved Capacity worth evaluating once the live event calendar is known.
- QVBR (Quality-Defined Variable Bitrate) encoding in MediaConvert (for VOD) and QVBRe in MediaLive (for live) can reduce CDN egress costs by 25–40% versus CBR at equivalent quality, directly contributing to Elena's 25% cost reduction target.
- AWS Budgets alerts scoped to MediaLive and CloudFront should be configured from day one of Phase 2 with threshold alerts at 80% and 100% of event-day estimates. This directly addresses "the board hates surprises."

**Migration path:**
- The canonical template assumes a greenfield deployment: configure, deploy, point encoders at the new endpoint. AuroraStream cannot do this — the custom transcoding pipeline is in production and a hard cutover creates live-event risk.
- Required migration approach: parallel-run the AWS Elemental pipeline alongside the existing custom transcoder for at least one live event before cutover. The strangler-fig proxy (API Gateway, see next section) routes a percentage of live traffic to the new pipeline, increasing progressively as quality is validated. This is not in the canonical template and must be designed explicitly for Phase 2.
- VOD transcoding (MediaConvert) should be migrated before live (MediaLive) — lower risk, same technology family, no real-time SLA. This provides team confidence and process validation before the higher-stakes live event cutover.

---

## AWS Reference Architecture: Monolith to Microservices (Strangler Fig on AWS)

- **Source:** [Strangler fig pattern — AWS Prescriptive Guidance](https://docs.aws.amazon.com/prescriptive-guidance/latest/cloud-design-patterns/strangler-fig.html) | [Seamlessly migrate on-premises legacy workloads using a strangler pattern — AWS Architecture Blog](https://aws.amazon.com/blogs/architecture/seamlessly-migrate-on-premises-legacy-workloads-using-a-strangler-pattern/)
- **Important note on tooling:** The canonical pattern documentation references AWS Migration Hub Refactor Spaces as the proxy layer automation tool. **Refactor Spaces is no longer open to new customers as of 2025-11-07.** AuroraStream must use Amazon API Gateway directly as the proxy/facade layer — which the Architecture Blog post explicitly endorses as the primary implementation path regardless of Refactor Spaces.

### Canonical pattern summary

The strangler fig pattern replaces a monolith incrementally by wrapping it in a proxy layer that routes traffic to either the legacy system or new microservices. The canonical AWS implementation:

1. **Lift-and-shift the monolith first** to EC2 + RDS (or keep on-prem during early phases), establishing network connectivity via Direct Connect or Site-to-Site VPN.
2. **Deploy API Gateway as the proxy facade** in front of the monolith. Initially 100% of traffic routes to the monolith through the proxy.
3. **Extract services one at a time** by capability boundary (using Domain-Driven Design to identify bounded contexts). Each extracted service gets its own compute (Lambda or ECS Fargate), data store, and API Gateway route.
4. **Implement an Anti-Corruption Layer (ACL)** inside the monolith to redirect intra-monolith calls to the extracted microservice's new interface. The ACL is removed once all dependent services have migrated.
5. **Synchronise data** between the new microservice's data store and the monolithic database during transition, using a queue and agent for eventual consistency. Treat this as tactical until the monolith is decommissioned.
6. **Decommission the monolith** once all services are extracted and the API Gateway skeleton handles all traffic.

**AWS services in the canonical pattern:**
- Network connectivity: AWS Direct Connect, Site-to-Site VPN
- Proxy / routing: Amazon API Gateway (with private integrations to EC2 or ECS)
- Load balancing: Network Load Balancer (for EC2-backed routes)
- Extracted services compute: AWS Lambda (serverless) or Amazon ECS with Docker
- Security: AWS WAF, GuardDuty, Shield Advanced
- Observability: CloudWatch, X-Ray, CloudTrail
- Data synchronisation: SQS (event queue) + synchronising agent

**Design principles the pattern enforces:**
- Services migrate independently — no dependency on completing other services first
- The monolith remains functional throughout; risk is isolated per extraction
- Business can continue adding features to new microservices while monolith is live

### Adaptations required for AuroraStream

**Scale:**
[ASSUMPTION: Peak concurrent streams unknown — BLOCKER. The proxy layer (API Gateway) is serverless and scales to any traffic volume without pre-configuration. EC2 monolith behind the proxy is the constrained component — Auto Scaling Group with target tracking is required from Phase 1 to handle live event spikes on the monolith before services are extracted.]

- [ASSUMPTION: Content catalogue API is likely the highest-read-throughput extracted service. If read volume exceeds 10,000 req/s sustained, Lambda + API Gateway is the right first extraction target — it scales horizontally without capacity planning. Verify access patterns with Sofia's team.]
- ElastiCache Serverless for session/cache layer eliminates capacity planning at the data tier during the transition period when both the monolith and extracted services need cache access.

**Compliance:**
- The canonical pattern is cloud-agnostic and does not address data residency. All extracted microservices for AuroraStream must deploy exclusively within EU regions (eu-west-1 primary). API Gateway regional endpoints (not edge-optimised) must be used to ensure request processing stays within the EU. Edge-optimised API Gateway endpoints route through CloudFront and process requests at APAC/US edge nodes — this would violate Ravi's data residency requirement for any endpoint handling PII or user session data.
- CloudFront signed URLs (for content authorisation) must be generated within the EU region and must not expose PII to APAC CloudFront edge infrastructure. The signing key must be a KMS CMK in eu-west-1 only.
- Each extracted microservice must have its own CloudTrail trail, service-level access logs, and VPC Flow Logs. Ravi's "no black-box" requirement means every service's data flows must be documentable end-to-end. This is more work per extraction than the canonical pattern acknowledges — budget 1–2 days per service for audit log configuration and ADR documentation.
- SCP (Service Control Policy) at the AWS Organisation level should restrict all AuroraStream accounts to eu-west-1 and eu-central-1 only, preventing any accidental resource creation in non-EU regions. This is a one-time setup in Phase 1 that protects all subsequent phases.
- AWS Config rules (e.g., `restricted-regions`, `kms-cmk-not-scheduled-for-deletion`) should be deployed in Phase 1 to provide Ravi with continuous compliance monitoring — not a point-in-time audit.

**Team:**
- The canonical pattern assumes teams familiar with Domain-Driven Design for service boundary identification. Sofia's team has no stated DDD experience. The first extraction targets should be chosen by pain/coupling analysis rather than DDD purity: transcoding pipeline (highest operational pain, lowest coupling to core monolith state), content catalogue (stateless read path, good Lambda candidate), then auth (more coupling, needs careful ACL design). Do not attempt to do full DDD event storming before Phase 1 is complete — defer domain modelling to Phase 3 prep.
- The canonical ACL is described as a class within the monolith. The Java monolith will need modification — Sofia's team must be resourced for this. Estimate 1–2 sprint-weeks per service extraction for ACL + route changes, in addition to the new service build.
- Fargate is chosen over EKS specifically for team capacity: Fargate abstracts container orchestration entirely, no Kubernetes control plane to manage. [ASSUMPTION: Docker experience exists — verify with Sofia. If not, add 2–3 weeks for container basics in Phase 3 prep.]
- The data synchronisation agent (queue + sync) adds operational complexity during transition. Use SQS with dead-letter queues and configure CloudWatch alarms on queue depth to detect sync lag. This is non-negotiable — without it, the monolith's remaining code that reads data owned by extracted services will fail or see stale data.

**Cost:**
- During the transition period (Phases 3–4, months 7–12), AuroraStream will run both the EC2 monolith and the new Fargate services simultaneously. [ASSUMPTION: Dual-running adds 15–25% to steady-state compute costs during this window — Elena must be briefed on this as a known transition cost, not a surprise on the monthly bill.] EC2 Reserved Instance commitment should be 1-year only (not 3-year) for the monolith, given planned decommission in Phase 5.
- Lambda + API Gateway for the first extractions (transcoding API, content catalogue) costs near-zero at low-to-moderate request rates — this is a direct per-extraction cost saving that can be reported to Elena as each service migrates.
- AWS Cost Explorer tags should be applied per service from day one so extracted microservice costs are visible independently of the monolith cost. This enables Elena to see the unit economics improve as each service migrates.

**Migration path:**
- Unlike the canonical pattern (which assumes a greenfield AWS account with the monolith already on EC2), AuroraStream starts on-premises. Phase 1 must establish connectivity (Direct Connect or Site-to-Site VPN) before the proxy layer can intercept traffic. [ASSUMPTION: If the topology is confirmed as hybrid (some components already in cloud), this step may be scoped differently — BLOCKER pending Sofia's topology clarification.]
- The proxy facade (API Gateway) should be introduced in Phase 3 (not Phase 1) because Phase 1 stabilises the monolith on EC2 first. Introducing a new routing layer on top of an unstable monolith before CI/CD and observability are in place adds risk without benefit.
- Service extraction order for AuroraStream, based on coupling analysis from discovery:
  1. **Transcoding API** (Phase 3) — replaces custom transcoding calls with AWS Elemental MediaConvert/MediaLive API wrapper; lowest data coupling, highest operational relief, directly eliminates the custom pipeline that is the primary pain point
  2. **Content catalogue** (Phase 3) — stateless read path, good Lambda candidate, enables CDN cache-keying improvements
  3. **Authentication / signed URL service** (Phase 3) — enables CloudFront signed URL auth independent of monolith session state
  4. **Remaining services** (Phase 4–5) — sequence determined by dependency map (Elena/Sofia action item from discovery)

---

## AWS Well-Architected Guidance

- **Source:** [AWS Well-Architected Streaming Media Lens](https://docs.aws.amazon.com/wellarchitected/latest/streaming-media-lens/streaming-media-lens.html)

### Pillars most relevant to this workload

| Pillar | Relevance to AuroraStream | Weight |
|--------|--------------------------|--------|
| **Reliability** | No DR strategy exists; live events have real-time SLAs; dual AZ/pipeline redundancy is required | Critical |
| **Security** | GDPR / EU data residency hard requirement; Ravi's audit visibility mandate; prior incident history | Critical |
| **Cost Optimisation** | Elena's 25% reduction target; runaway bill during live events; cost predictability mandate | Critical |
| **Operational Excellence** | Sofia's "every deployment is a gamble"; fragmented logging; no IaC; 30% team capacity | High |
| **Performance Efficiency** | APAC latency spikes; CDN performance issues; live event scaling | High |
| **Sustainability** | Lower priority for this engagement; managed services + on-demand provisioning improves carbon footprint vs. always-on on-prem | Low |

### Key recommendations (Streaming Media Lens, applied to AuroraStream)

**Reliability (SM_REL1):**
- Document all workload dependencies before Phase 2 begins. The Lens explicitly calls out Signal Contribution (live ingest), Media Processing, Media Origin, and DRM/Authentication as *hard dependencies* — failure in any causes full outage. AuroraStream currently has no redundancy in any of these. Treat each as a Phase 2 critical delivery item.
- For live streaming: MediaLive Standard channel (two pipelines, one per AZ) with two redundant input feeds is the minimum for a production workload. The canonical Live Streaming on AWS template implements this — AuroraStream should adopt it as the baseline. Single-pipeline (Dev) channels are explicitly not suitable for live events with SLAs.
- Design soft dependencies (CMS, analytics) to degrade gracefully — if the CMS is unavailable, live streaming must continue. This is particularly relevant during the migration period when the monolith is being stabilised.
- VOD origin reliability: After MediaConvert transcodes content to S3, S3 Cross-Region Replication (EU-only: eu-west-1 to eu-central-1) provides origin redundancy. CloudFront serves from cache during brief origin disruptions — the cache hit rate must be monitored (CloudWatch metric: `CacheHitRate` per distribution).
- [ASSUMPTION: RTO/RPO targets remain unresolved BLOCKERs. Aurora Global Database (Phase 4) achieves RPO < 1 second and RTO ~1 minute for the data layer. For the application tier (EC2 monolith during Phases 1–2), warm-standby in eu-central-1 achieves RTO ~2–4 hours — verify whether this is acceptable against actual targets.]

**Security:**
- EU data residency boundary: stateful data (Aurora PostgreSQL, ElastiCache, S3 content metadata, user PII) stays exclusively in eu-west-1 / eu-central-1. CloudFront edge nodes (including APAC) receive only stateless encoded video segment files — no PII traverses APAC infrastructure. This architectural boundary must be enforced technically (S3 bucket policies, VPC endpoint policies, SCP region restriction) and documented in an ADR for Ravi's approval.
- KMS customer-managed keys (CMKs) with single-region scope (eu-west-1) must be used for Aurora, S3 (content bucket), Secrets Manager (CDN Identifier), and ElastiCache. AWS-managed keys are not sufficient — they do not provide the explicit key governance Ravi requires. Key deletion policies and key usage CloudTrail events must be enabled.
- Full audit trail required per the Lens: CloudTrail organisation-trail (all regions, S3 delivery to eu-west-1 audit bucket), MediaLive event logs, MediaPackage access logs, CloudFront access logs (standard logging to S3), Aurora audit log (via parameter group: `general_log`, `slow_query_log`), VPC Flow Logs (eu-west-1 and eu-central-1). This is not optional for Ravi — build the log delivery pipeline in Phase 1 before any managed service is deployed.
- AWS Config continuous compliance rules from Phase 1: `restricted-regions`, `encrypted-volumes`, `rds-storage-encrypted`, `s3-bucket-public-read-prohibited`, `kms-cmk-not-scheduled-for-deletion`. Provide Ravi with Config dashboard access so compliance is self-service, not SA-dependent.

**Cost Optimisation:**
- QVBR encoding (MediaLive for live, MediaConvert for VOD) is the single highest-ROI cost action for a streaming platform. QVBR reduces CDN egress by encoding at the minimum bitrate required for target quality, versus CBR which wastes bits on static/low-motion scenes. AWS-reported savings: 25–40% CDN egress reduction at equivalent quality. This directly contributes to Elena's 25% target and is available from Phase 2 at no additional service cost.
- Live event cost management: AWS Budgets with CloudWatch alarm triggers scoped per MediaLive channel and CloudFront distribution. Set alerts at 80% and 100% of pre-event estimates. MediaLive Reserved Capacity (monthly commitments for predictable event schedules) can reduce per-channel-hour cost by ~20–30%. Evaluate after the first 3 months of live event data is available in Phase 2.
- ElastiCache Serverless (Phase 4) eliminates cluster over-provisioning — pay for actual cache capacity consumed, not reserved node capacity. Particularly cost-effective for AuroraStream's variable live-event traffic pattern.
- Aurora PostgreSQL with Aurora Serverless v2 (for non-peak periods) or provisioned instances with Reserved Instance pricing (for predictable baseline) — the right choice depends on peak-to-baseline traffic ratio, which is unknown. [ASSUMPTION: Evaluate after 90 days of CloudWatch metrics in Phase 1.]

**Operational Excellence:**
- The Lens explicitly recommends CloudTrail and service-level logs for observability. Phase 1 must deliver centralised logging (CloudWatch Logs Insights) and distributed tracing (X-Ray) before Phase 2 media service extraction begins. Sofia's "every deployment is a gamble" maps directly to the absence of deployment observability — CodePipeline + CodeDeploy blue/green deployments are the remedy.
- Post-mortem culture: the Lens recommends learning from failures. AuroraStream has no current incident response process. Build a basic runbook and RCA template as part of Phase 1 operational foundations — this is a low-effort, high-Ravi-confidence deliverable.

---

## Industry Case Studies / Analogues

### StreamAMG — Sports OTT Platform (UK/EU)

**Source:** [StreamAMG AWS Case Study](https://aws.amazon.com/solutions/case-studies/StreamAMG-case-study/)

**Relevance to AuroraStream:** StreamAMG is a direct operational analogue — sports and media content delivery, live streaming at peak events, OTT platform architecture. Key data points:

- Delivered 2.9 million streams during a single season launch with near-zero downtime
- Handled 500% traffic uplift (400–500% above normal season baseline) without service interruption — directly comparable to AuroraStream's live event spike problem
- Platform redesign completed in 12 weeks — comparable to AuroraStream's 90-day Phase 1 ambition
- Architecture: API Gateway + Lambda (serverless compute), CloudFront (CDN), DynamoDB (metadata), ElastiCache for Memcached (caching), Data Firehose (real-time analytics), CloudWatch (observability)
- Cost model shifted from always-on peak capacity provisioning to pay-per-use — equivalent to AuroraStream's cost predictability mandate

**Delta for AuroraStream vs. StreamAMG:**
- StreamAMG built greenfield on AWS; AuroraStream is migrating from on-premises (strangler-fig, not rebuild)
- StreamAMG uses DynamoDB for metadata; AuroraStream stays on Aurora PostgreSQL (team familiarity, GDPR-compatible, schema-compatible migration from existing PostgreSQL)
- StreamAMG is UK-based; AuroraStream has an explicit EU data residency requirement with a specific prior incident — requires more explicit residency controls than a standard EU deployment

### Avex (Japan) — Live Concert Streaming

**Source:** [Avex — Live Streaming on AWS with CloudFront Case Study](https://aws.amazon.com/solutions/case-studies/avex-cloudfront-case-study/)

**Relevance to AuroraStream:** Live event streaming with hard deadlines, zero-interruption SLA, APAC delivery via CloudFront.

- Deployed MediaLive + MediaPackage + CloudFront stack in days after months of testing — confirms that the Live Streaming on AWS reference architecture is production-deployable on short timelines by small teams
- Zero interruptions across multiple live performances with high concurrent viewers
- Cost model: on-demand services (pay only when streaming), with Reserved Instances planned for predictable events — matches Elena's cost predictability requirement
- Deployed for APAC audience delivery via CloudFront; no specific latency metrics disclosed, but zero-interruption confirmed at event scale

**Delta for AuroraStream vs. Avex:**
- Avex built from scratch; AuroraStream is migrating existing infrastructure
- AuroraStream has an EU origin requirement (eu-west-1) plus APAC delivery — Avex likely deployed closer to APAC origin. Origin Shield placement matters more for AuroraStream given the geographic distance between EU origin and APAC viewers.

---

## Migration Approach

### Why strangler-fig specifically fits AuroraStream

The three discovery constraints that rule out every other migration pattern are:

1. **Team capacity (30% of 12 engineers):** A big-bang migration requires the full team in sustained parallel-run mode. A rebuild requires net-new headcount. Only strangler-fig allows the team to migrate one service at a time, with the monolith still running and serving traffic, so BAU maintenance load does not accumulate against a hard deadline.

2. **Monolith brittleness ("every deployment is a gamble"):** Sofia's characterisation of releases as "a gamble" means the monolith has insufficient test coverage and unknown failure modes. A big-bang migration would expose all of those failure modes simultaneously at cutover. Strangler-fig exposes them one service boundary at a time, in a controlled environment, with rollback available (reroute API Gateway traffic back to the monolith).

3. **CISO's prior incident and trust deficit:** Ravi was burned by a migration that mishandled data residency. A big-bang migration requires trusting that the new architecture works end-to-end before the first production traffic hits it. Strangler-fig allows each extracted service to be compliance-reviewed by Ravi before it receives production traffic — the proxy layer makes the cutover incremental and reversible.

**The Fargate (not EKS) choice within the strangler-fig:**
ECS Fargate was chosen over EKS because Fargate abstracts all container orchestration — no Kubernetes control plane, no node groups, no cluster upgrades. A 12-person team with zero IaC experience cannot safely operate a production EKS cluster within a 90-day Phase 1. Fargate tasks are declared in Terraform as ECS task definitions; the team interacts with them via the same IaC toolchain they learn in Phase 1 rather than learning Kubernetes simultaneously.

**The proxy insertion timing:**
API Gateway as the proxy facade is introduced in Phase 3 (not Phase 1), deliberately. Phase 1 stabilises the monolith on EC2 with CI/CD and observability. Phase 2 extracts the media pipeline (which connects to the monolith via API, not via intra-process calls). Phase 3 is when intra-monolith service extraction begins, which is when the proxy is needed. Introducing the proxy before the team has working CI/CD and observability would add an unvalidated routing layer on top of an already fragile system.

---

## Phase Breakdown

**Phase 1 (Months 1–3): IaC Foundations and Operational Stabilisation**

*What gets built:*
- Terraform workspace, module structure, and remote state (S3 + DynamoDB state locking) — starting from zero IaC experience; incremental module introduction per sprint
- AWS CodePipeline + CodeBuild replacing manual CI/CD; CodeDeploy blue/green for the monolith — eliminates Sofia's "every deployment is a gamble"
- Amazon CloudWatch + AWS X-Ray: centralised log aggregation (CloudWatch Logs Insights), distributed tracing, CloudWatch dashboards for key service metrics; this is the observability foundation every subsequent phase depends on
- Audit log delivery pipeline: CloudTrail organisation trail → S3 (eu-west-1, KMS CMK); VPC Flow Logs; AWS Config continuous compliance rules (`restricted-regions`, `encrypted-volumes`, `s3-bucket-public-read-prohibited`) — built before any other service is deployed, to satisfy Ravi's requirement for full audit visibility from day one
- SCP at the AWS Organisation level: restrict all AuroraStream accounts to eu-west-1 and eu-central-1 only
- EC2 monolith stabilisation: lift-and-shift to EC2 (eu-west-1), Auto Scaling Group, Application Load Balancer, VPC with private subnets; Direct Connect or Site-to-Site VPN for hybrid connectivity [ASSUMPTION: hybrid topology confirmed — if fully on-prem, add Direct Connect provisioning time of 4–8 weeks]
- Amazon RDS Aurora PostgreSQL migration (schema-compatible with existing PostgreSQL via AWS DMS); Multi-AZ in eu-west-1; Aurora Audit Log enabled (parameter group); retain PostgreSQL compatibility to minimise monolith code changes

*Why Phase 1 first:*
Phase 1 delivers the operational relief that Sofia needs ("every deployment is a gamble" is fixed), the observability that Ravi needs (audit trail active before Phase 2 media services launch), and the cost controls that Elena needs (AWS Budgets alerting, Reserved Instance baseline). It also builds the Terraform and CI/CD muscles the team needs to execute Phases 2–5 competently. Phase 1 is the prerequisite for everything else — if it is rushed, every subsequent phase inherits the risk.

*Phase 1 success criteria for Elena:* Stable CI/CD pipeline in production; CloudWatch dashboard showing monolith health; first AWS Budgets alert configured.
*Phase 1 success criteria for Ravi:* CloudTrail active and delivering to eu-west-1 audit bucket; AWS Config compliance rules green; Aurora data encrypted with CMK.
*Phase 1 success criteria for Sofia:* Team has completed 3 Terraform modules and 2 CodePipeline deployments; no "gamble" deployments since Phase 1 launch.

---

**Phase 2 (Months 4–6): AWS Elemental Media Stack + S3 + CloudFront**

*What gets built:*
- **AWS Elemental MediaConvert (VOD):** replaces custom transcoding pipeline for on-demand content; QVBR encoding profile configured; S3 (eu-west-1) as input and output bucket; IAM role with least-privilege MediaConvert access; CloudWatch Events trigger on job completion
- **AWS Elemental MediaLive + MediaPackage (live):** Standard channel (dual pipeline, dual AZ); MediaPackage with CDN Identifier (stored in Secrets Manager, encrypted with KMS CMK eu-west-1); QVBR encoding; MediaLive event logs and MediaPackage access logs delivered to CloudWatch
- **S3 content origin:** eu-west-1 primary bucket; eu-central-1 replication bucket (Cross-Region Replication, EU-only); S3 bucket policies blocking public access and non-EU replication; S3 Lifecycle policies for encoded segment retention
- **Amazon CloudFront + Origin Shield:** Distribution with MediaPackage endpoints and S3 bucket as origins; Origin Shield enabled in ap-southeast-1 (Singapore) [ASSUMPTION: adjust POP if APAC traffic analysis from Phase 1 metrics indicates ap-northeast-1 is better]; CloudFront access logs to S3 (eu-west-1 audit bucket); no PII in CloudFront distributions
- **Parallel-run and cutover:** VOD migrated first (lower risk); at least one live event run on the new MediaLive pipeline in parallel with the existing custom transcoder before cutover; AWS Budgets alert configured on CloudFront egress and MediaLive channel hours

*Why this order:*
The custom transcoding pipeline is AuroraStream's highest operational pain point ("high operational overhead") and has the lowest coupling to the monolith's core business logic. Extracting it in Phase 2 delivers immediate operational relief and APAC latency improvement — both reportable to Elena and the board before Q4 budget opens.

---

**Phase 3 (Months 7–9): First Fargate Services Extracted from Monolith**

*What gets built:*
- **API Gateway as proxy facade:** Regional API Gateway (not edge-optimised — keeps request processing within EU) deployed in front of the monolith EC2 instances; initially 100% of API traffic routes through the proxy to the monolith, with route-level visibility for future service extraction
- **Transcoding API service (Fargate):** First extraction; wraps MediaConvert/MediaLive API calls in a Fargate service, removing the last custom transcoding code from the monolith; ACL within the monolith redirects transcoding calls to the new Fargate service endpoint via the proxy
- **Content catalogue service (Fargate):** Second extraction; stateless read path serving content metadata from Aurora PostgreSQL; high read throughput candidate; enables downstream CDN cache-keying improvements
- **Authentication / signed URL service (Fargate):** Third extraction; generates CloudFront signed URLs with KMS CMK (eu-west-1) — decouples content authorisation from monolith session management; enables the delivery tier to validate access without hitting the monolith for every stream start
- **ECS Fargate cluster:** eu-west-1; task definitions in Terraform; ECR for container images; CodePipeline + CodeDeploy blue/green for each Fargate service; X-Ray tracing enabled per service
- **SQS data synchronisation:** Queue + synchronising agent for each extracted service's data store to keep the monolith database eventually consistent during the transition period

*Why Fargate, not Lambda, for these services:*
The content catalogue and auth services have non-trivial startup state (connection pools, config loading) that makes Lambda cold starts unpredictable under the latency requirements of a live streaming platform. Fargate containers run persistently with warm connection pools. Lambda remains appropriate for event-driven, stateless tasks (MediaConvert job trigger, S3 event handlers).

---

**Phase 4 (Months 10–12): Aurora Global Database EU-Only DR + ElastiCache Serverless**

*What gets built:*
- **Aurora Global Database:** Add eu-central-1 as a Global Database secondary region; replication within EU only (eu-west-1 → eu-central-1, no replication to non-EU regions); RPO < 1 second for the data layer; RTO ~1 minute for managed failover; Aurora Global Database write forwarding disabled (reads from secondary, writes to primary only) to avoid split-brain
- **Aurora Serverless v2 evaluation:** [ASSUMPTION: If Phase 1–3 CloudWatch metrics show high peak-to-baseline traffic ratio, Aurora Serverless v2 may reduce cost vs. fixed provisioned instance. Evaluate at Phase 4 planning based on 6 months of actual traffic data.]
- **ElastiCache Serverless (eu-west-1):** Replaces provisioned ElastiCache cluster; auto-scales cache capacity without manual node sizing; eliminates over-provisioning cost during non-peak periods; compatible with the existing Redis client used by the monolith (verify Redis API compatibility version before migration)
- **DR runbook:** First tabletop exercise for the Aurora Global Database failover; validate RTO against targets once finally provided by Elena/Ravi; document the runbook in the `00-discovery/` folder and present to Ravi for compliance sign-off

*Why Phase 4 for Aurora Global Database (not Phase 1):*
Aurora Global Database adds replication overhead and cross-region complexity. Before Phase 4, the data layer is protected by Aurora Multi-AZ within eu-west-1 (Phase 1). The full Global Database DR configuration is a separate, materially more complex capability that requires the team to be confident with Aurora operations first. Phase 4 is also when the monolith is largely decomposed — operating a Global Database migration against a stable, well-understood data access pattern is far lower risk than doing it against an active monolith with unknown query patterns.

---

**Phase 5 (Months 13–16): Final Monolith Decommission + Security Hardening**

*What gets built:*
- **Remaining service decomposition:** Extract remaining monolith services per the dependency map (outstanding action item from Elena/Sofia — must be resolved before Phase 5 planning). Sequence follows the same pattern as Phase 3: identify bounded context, build Fargate service, implement ACL, migrate route in API Gateway, synchronise data, decommission ACL
- **Final monolith decommission:** Once all routes in API Gateway point to Fargate services and the EC2 monolith receives zero traffic, terminate the EC2 instances and decommission the Auto Scaling Group. Historical data migrated to per-service data stores. Remove SQS synchronisation agents.
- **AWS WAF:** Web ACL in front of CloudFront and API Gateway; managed rule groups (AWS Core Rule Set, Known Bad Inputs); rate-based rules for live event DDoS mitigation; geo-blocking rules for any regions that are contractually or regulatorily excluded
- **Amazon GuardDuty:** Enable across all EU regions with findings delivered to CloudWatch Events → SNS; integrate with Ravi's security team alerting workflow
- **AWS Security Hub:** Enable CIS AWS Foundations Benchmark and AWS Foundational Security Best Practices standards; compliance dashboard for Ravi providing continuous posture visibility without requiring SA involvement; Security Hub findings aggregated from both eu-west-1 and eu-central-1

*Why WAF and GuardDuty in Phase 5 (not Phase 1):*
WAF and GuardDuty require a stable, well-understood traffic pattern to tune effectively. WAF rate-based rules configured against Phase 1 traffic baselines will be wrong by Phase 5 when Fargate services handle the API layer. Deploying them in Phase 5 against the final architecture is more operationally accurate. However, basic GuardDuty for threat detection (not WAF tuning) should be enabled in Phase 1 at the network level — this is a low-effort, high-security-value action that can be added to the Phase 1 scope without material effort. Flag this to Ravi as a Phase 1 addition.

---

## Open Unknowns That Affect This Document

The following BLOCKERs from Phase 1 remain unresolved. Each has a direct implication for this reference architecture document:

| Gap | Implication for reference-architectures.md |
|-----|---------------------------------------------|
| Peak concurrent streams unknown | MediaLive channel sizing, CloudFront PoP count, and Origin Shield placement are all [ASSUMPTION] — verify before Phase 2 execution planning |
| APAC traffic share unknown | Single Origin Shield node (ap-southeast-1) assumed — may need ap-northeast-1 or dual nodes |
| RTO/RPO targets unknown | Aurora Global Database achieves RPO < 1s / RTO ~1min (data layer); application tier RTO in Phase 1–2 is ~2–4 hours — verify acceptability |
| On-prem vs. hybrid topology unconfirmed | Direct Connect vs. Site-to-Site VPN selection and Phase 1 timeline impact; hybrid topology may simplify sequencing |
| Content library size unknown | S3 storage tier selection, MediaConvert parallelisation strategy, and Lifecycle policy design are [ASSUMPTION] |
| Integration dependencies (billing/analytics) unknown | Service extraction sequencing in Phase 3 may need to be reordered if billing is tightly coupled to the monolith — Elena's outstanding action item |
