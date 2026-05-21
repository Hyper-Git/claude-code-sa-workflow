# Validation Summary: AuroraStream Entertainment
**Date:** 2026-05-21
**Architecture:** Option B — Strangler-Fig Modernisation (ECS Fargate)
**Status:** Draft — Gate 3 human review required

---

## Overall Assessment

| Validator | Posture | Critical Issues |
|-----------|---------|----------------|
| Security & Compliance | AMBER | PCI DSS applicability unconfirmed; WAF deferred too long |
| Scalability & Performance | AMBER | EC2 monolith bottleneck during transition; RDS Proxy missing |
| Cost Estimate | AMBER | 25% reduction unverifiable without cost baseline (BLOCKER-3) |
| CTO Challenge Prep | READY | 12 questions prepared with full answers |
| Regional Outage Risk | AMBER | eu-west-1 single-region exposure during Phase 1–3 |

**The architecture is sound for production. The blockers are informational gaps, not design flaws.** All AMBER ratings resolve with customer-provided data (scale numbers, cost baseline, PCI scope, RTO/RPO targets) — not architectural redesign, with one exception: WAF should be moved from Phase 5 to Phase 2.

---

## Regional Outage Risk Assessment

### Architecture's EU Multi-Region Design

Option B places all stateful data in eu-west-1 (Ireland) with EU-only DR replication to eu-central-1 (Frankfurt). This is the correct configuration for GDPR compliance — both ends remain within the EEA.

### Outage Scenario Analysis

| Scenario | Impact | Current Mitigation | Residual Risk |
|----------|--------|-------------------|---------------|
| **eu-west-1 AZ failure** | Single-AZ impact; auto-failover | Aurora Multi-AZ; ALB multi-AZ; ECS Fargate multi-AZ task placement | LOW — managed automatically |
| **eu-west-1 full region failure** | Platform down until failover | Aurora Global Database failover to eu-central-1: RPO < 1s, RTO ~1 min (data layer) | MEDIUM — application tier has no automated failover in Phases 1–3 |
| **eu-central-1 failure (DR region)** | DR capability lost | Primary remains in eu-west-1; no data loss | LOW — DR unavailable but primary unaffected |
| **CloudFront PoP failure (APAC)** | APAC CDN disruption | CloudFront routes to next available PoP automatically | LOW — CloudFront is globally redundant |
| **MediaLive pipeline failure (one pipeline)** | Live event continues on secondary pipeline | MediaLive Standard dual-pipeline; automatic input failover | LOW — dual-pipeline handles single pipeline loss |
| **MediaLive full channel failure** | Live event down | Manual channel restart; MediaPackage serves cached segments briefly | MEDIUM — ~2–5 min disruption for live events |
| **Internet connectivity to eu-west-1** | Partial degradation depending on provider path | CloudFront edge cache absorbs VOD traffic during brief disruptions | MEDIUM for live; LOW for VOD |

### Phase 1 Regional Risk: Most Exposed Period

During Phase 1 (months 1–3), the monolith is a single EC2 fleet in eu-west-1 with warm-standby DR only (RTO ~2–4 hours). Aurora Multi-AZ is in place (RTO ~30 seconds for the data layer), but the application tier has no automated failover. This is the highest regional risk period.

**Mitigation for Phase 1:**
- EC2 Auto Scaling across 2 AZs within eu-west-1 (not cross-region) — protects against AZ failure
- AMI backup schedule for the monolith fleet (daily AMIs to S3 in eu-west-1; cross-copy to eu-central-1 weekly)
- Manual runbook for eu-west-1 regional failover to a pre-warmed EC2 instance in eu-central-1 using the latest AMI
- Document RTO for the manual runbook — realistic estimate is 2–4 hours; brief Elena and Ravi explicitly

**From Phase 4 onwards (Aurora Global Database DR active):**
- Data layer failover: automated, RTO ~1 minute, RPO < 1 second
- Application tier failover (Fargate): ECS tasks in eu-central-1 can be started using the same task definitions and ECR images; promote Global Database secondary to primary; update Route 53 health check record
- Full platform failover RTO in Phase 4+: estimated 15–30 minutes with runbook; could be reduced to < 5 minutes with Route 53 Application Recovery Controller (ARC) — not currently in scope

### Is the DR Design Sufficient?

**Unknown — RTO/RPO targets are unresolved (BLOCKER-1).**

The architecture achieves:
- Data layer: RPO < 1 second, RTO ~1 minute (Aurora Global Database, from Phase 4)
- Application layer: RTO ~15–30 minutes with runbook (from Phase 4); RTO ~2–4 hours (Phase 1–3)
- CDN / VOD layer: RTO effectively 0 (CloudFront serves from cache during brief origin outages)
- Live events: RTO ~2–5 minutes (MediaLive channel restart or pipeline failover)

If Elena and Ravi's actual RTO requirement for the streaming platform is:
- **> 2 hours:** Current Phase 1 design meets it. No changes needed.
- **< 1 hour:** Phase 1 application-tier DR needs an active warm standby in eu-central-1 for the monolith. Adds ~$300–$600/month and 2–3 weeks of Phase 1 scope.
- **< 15 minutes:** Phase 3+ Fargate design with Route 53 ARC meets it. Phase 1 monolith needs upgrade. Adds scope and cost.
- **< 5 minutes:** Requires Route 53 ARC with active-active Fargate in both EU regions. Significant scope addition — closer to Option C's DR capability.

**Resolution required before Phase 1 execution planning.**

---

## Critical Issues Requiring SA Decision

The following issues require SA judgment before the Gate 3 findings are presented to the customer. These are not blocking the customer presentation — they are decisions the SA needs to make about what to change in the architecture before presenting.

### Issue 1: Move WAF to Phase 2 — RESOLVED (2026-05-21)

**Decision:** WAF moved to Phase 2.
**Changes made:** `architecture-summary.md` phase table updated; `security.tf` Phase 2 WAF block added (commented, ready to activate).
**Cost impact:** +$50–$150/month from Phase 2.

### Issue 2: Add RDS Proxy — RESOLVED (2026-05-21)

**Decision:** RDS Proxy added to Phase 1.
**Changes made:** `data.tf` — RDS Proxy resource, IAM role, target group, and target added. `security.tf` — RDS Proxy security group added; Aurora SG updated to accept only from proxy (not directly from EC2).
**Cost impact:** +$50–$150/month from Phase 1.

### Issue 3: PCI DSS Scope — RESOLVED (2026-05-21)

**Confirmed:** Third-party payment processor; no raw cardholder data in internal systems. Customer Account Portal handles tokenized data only. PCI scope = SAQ-A-EP. No CDE isolation required. WAF in front of Customer Account Portal (Phase 2) is the primary control. Architecture unchanged.

### Issue 4: Scale Numbers — RESOLVED (2026-05-21)

**Confirmed:** 45,000 peak concurrent, 900k MAU, 600 GB PostgreSQL, 40 GB Redis, 1,200 req/sec monolith, 1 TB/day transcoding, 85% CDN hit ratio (goal: 95%).
**Architecture change:** Redis upgraded from `cache.r6g.large` (13 GB) to `cache.r6g.2xlarge` (52 GB) in `variables.tf` — required to hold the 40 GB dataset. Aurora upgraded to `db.r6g.xlarge`. All other architecture components confirmed appropriate for the validated scale.

### Issue 5 (New): RTO/RPO Targets — RESOLVED WITH GAP (2026-05-21)

**Confirmed targets:**
- Tier 1 (Streaming): RTO 60 min, RPO 5 min
- Tier 2 (Content Management): RTO 4 hours, RPO 15 min
- Tier 3 (Internal Tools): RTO 24 hours, RPO 4 hours

**Assessment:**

| Failure Scenario | Tier 1 RTO/RPO | Met from Phase |
|-----------------|----------------|----------------|
| AZ failure within eu-west-1 | Aurora Multi-AZ: RPO ~0, RTO ~30s; ASG replaces instance in ~5 min | Phase 1 ✓ |
| eu-west-1 full region failure (data layer) | Aurora Multi-AZ snapshots to S3 eu-west-1 only; cross-region = daily backup only → RPO up to 24h until Phase 4 | **Phase 4** (Aurora Global Database) |
| eu-west-1 full region failure (application tier) | Pre-warmed AMI runbook in eu-central-1: ~30–45 min realistic → RTO 60 min achievable | Phase 1 (with runbook) |

**Gap to brief Elena and Ravi:** Tier 1 RPO 5 min for a full eu-west-1 region failure cannot be met until Phase 4 (Aurora Global Database active). During Phase 1–3, a region failure would have RPO up to several hours for Aurora data (last backup). AZ failures within eu-west-1 meet Tier 1 targets fully from Phase 1. Region failures are rare (AWS eu-west-1 has had one documented multi-hour outage in 10 years) but should be disclosed explicitly.

**Recommendation:** Add a Phase 1 action — enable Aurora cross-region automated snapshot copy to eu-central-1 (S3 cross-region replication of backup files). Cost: ~$30–50/month. Reduces region-failure RPO from "hours" to "since last snapshot" (typically under 1 hour with frequent snapshots). Not the same as Global Database RPO < 1 second, but materially better than nothing during Phase 1–3.

---

## Cost & Topology Data Received (2026-05-21)

| Item | Confirmed Value | Impact |
|------|----------------|--------|
| Current monthly spend | $185,000 | ROI story is 69–84% reduction — reframe from "25% target" to "$127k–$155k/month saving" |
| On-prem components | Monolith, PostgreSQL, Redis, transcoding | Phase 1 lift-and-shift plan confirmed ✓ |
| Already in AWS | Auth, analytics, customer portal | Phase 3 scope reduced — auth extraction not needed; integrate existing auth with API Gateway |
| "Fully cloud" target | End of 2027 | 12–15 month migration timeline fits ✓ |
| Existing connectivity | VPN or Direct Connect in place (hybrid already) | Phase 1 connectivity assumption validated; confirm capacity before Phase 1 |

**Region confirmed (2026-05-21):** Auth, analytics, and customer portal are deployed in eu-west-1 (Ireland) — the same region as the migration target. No GDPR issue. No cross-region latency concern. Phase 1 monolith lift-and-shift lands in the same region as the existing services; VPC peering or same-VPC integration is the only connectivity design needed.

---

## Top 5 Risks to Accept or Mitigate Before Presenting

| # | Risk | Recommended Action |
|---|------|--------------------|
| 1 | CDN stateless edge assumption unverified | Data classification inventory before Phase 2; Ravi-specific data flow review |
| 2 | RTO/RPO targets unknown | Resolve before Phase 1 execution planning; brief Elena + Ravi separately (streaming platform vs. CMS) |
| 3 | Scale numbers unknown | Sofia to provide before Phase 2 |
| 4 | PCI DSS scope unconfirmed | Ravi to confirm in follow-up call |
| 5 | Dual-running cost surprise (months 4–12) | Pre-brief Elena with month-by-month cost model before Gate 2B presentation |

---

## Consolidated Recommendations to Architecture

| Change | Priority | Monthly Cost Impact | Phase Affected |
|--------|---------|--------------------|-|
| Move WAF to Phase 2 | HIGH | +$50–$150 | Phase 2 → Phase 5 |
| Add RDS Proxy | MEDIUM | +$50–$150 | Phase 1 |
| Add AWS Inspector | MEDIUM (HIGH if PCI) | +$30–$80 | Phase 1 |
| Add ap-northeast-1 Origin Shield (if APAC > 40%) | LOW (scale-dependent) | +$200–$400 | Phase 2 |
| Route 53 ARC for active-active DR (if RTO < 5 min required) | TBD — BLOCKER-1 | +$500–$1,000 | Phase 4 |

---

## Gate 3 Sign-Off Questions for SA

Before presenting to the customer, the SA should be able to answer yes to all of the following:

- [ ] Has Elena been briefed on the transition-period cost bump (months 4–12)? Is she prepared to explain it to the board?
- [ ] Has Ravi been scheduled for a one-on-one pre-brief on data residency controls before the group presentation?
- [ ] Has the SA confirmed with Elena and Ravi the RTO/RPO targets for (a) the streaming platform and (b) the CMS separately?
- [ ] Has Sofia confirmed Docker experience exists on the team, or has a containerisation workshop been scoped into Phase 1?
- [ ] Has WAF been moved to Phase 2 in the architecture plan?
- [ ] Has RDS Proxy been added to the Phase 1 Terraform scope?
- [ ] Has the PCI DSS applicability question been sent to Ravi with a requested response date?
- [ ] Has the TAM been debriefed for internal account intelligence before the Gate 2B presentation?
