# Scalability & Performance Review: AuroraStream Entertainment
**Date:** 2026-05-21
**Architecture:** Option B — Strangler-Fig Modernisation (ECS Fargate)
**Validator:** Scalability Review Agent
**Status:** Draft — Gate 3 human review required

---

## Executive Summary

The steady-state Option B architecture scales well for a mid-market streaming platform. CloudFront + Origin Shield handles APAC delivery elastically, Aurora Global Database scales reads globally, and ECS Fargate auto-scales per extracted service. However, **three bottlenecks exist in the transition period (Phases 1–3)** that require explicit design attention: the EC2 monolith is the primary scaling constraint during migration, Aurora write throughput at peak live-event load is a risk, and the SQS synchronisation queue between the monolith and extracted Fargate services introduces eventual consistency lag. All three are manageable — but need to be surfaced to Sofia's team before Phase 1 begins.

**Scalability posture: AMBER** — sound end-state design, transition-period bottlenecks need explicit mitigation plans.

---

## 1. APAC Latency — CloudFront + Origin Shield

### Assessment: PASS

CloudFront with Origin Shield in ap-southeast-1 (Singapore) is the correct architectural pattern for AuroraStream's APAC latency problem. The Origin Shield collapses all APAC edge-to-origin requests into a single regional hop to Singapore before crossing the Atlantic to eu-west-1, which AWS reports reduces p90 first-byte latency by 56–67% for cross-region fetches.

**What scales automatically:**
- CloudFront edge capacity is AWS-managed — no provisioning required regardless of traffic volume
- Origin Shield scales transparently with request volume
- MediaPackage ABR (HLS/DASH/CMAF) output adapts to client bitrate without origin involvement for cached segments

**Conditions where this design needs revisiting:**
- If APAC traffic exceeds ~40% of total traffic, a second Origin Shield node in ap-northeast-1 (Tokyo) for Japan/Korea audiences would reduce latency further — currently a single Singapore node serves all APAC
- If live event concurrent streams regularly exceed 500,000, a dedicated CloudFront distribution with higher default limits (quota increase request to AWS) is warranted before events — not a design change, but an operational procedure
- If content library exceeds 100 TB, S3 Intelligent-Tiering and a MediaConvert parallelisation strategy should be explicitly designed before Phase 2

**Recommendation:** Request scale numbers from Sofia (peak concurrent streams, APAC %, content library size) before finalising Phase 2 CloudFront configuration. These numbers are flagged as blockers in project-context.md.

---

## 2. Live Event Scalability — MediaLive + MediaPackage

### Assessment: PASS with conditions

MediaLive Standard channel (dual-pipeline, dual-AZ) provides redundancy for live event encoding. The dual-pipeline configuration means a single pipeline failure does not interrupt the stream — automatic failover occurs within seconds.

**Scaling model for live events:**
- MediaLive is billed per input-hours, not per viewer — cost is predictable regardless of concurrent stream count
- MediaPackage scales ABR packaging elastically — no capacity planning required
- CloudFront serves packaged segments from cache — origin load does not grow linearly with viewer count

**Bottleneck risk: Live event spike origin load**
During the first few seconds of a major live event (simultaneous tune-in), CDN cache is cold. A 100,000-viewer simultaneous tune-in will generate a cold-cache storm of requests to MediaPackage origin before CloudFront populates. This is a well-known pattern ("thundering herd").

**Mitigation:** Configure CloudFront origin request policies to consolidate cache misses (request collapsing). MediaPackage supports this natively. Also enable CloudFront Shield Advanced (included in WAF Advanced) for live event DDoS protection during high-profile events.

---

## 3. EC2 Monolith — Primary Bottleneck During Transition (Phases 1–3)

### Assessment: AMBER — requires explicit capacity planning

The Java monolith on EC2 (eu-west-1) is the primary scaling constraint during the transition period. Unlike the Fargate services that auto-scale per extracted service, the monolith scales via EC2 Auto Scaling Groups, which:
- Has a cold start delay (EC2 instance launch: 2–5 minutes vs. Fargate task: 30–90 seconds)
- Is constrained by the monolith's internal thread pool and connection pool sizing
- Cannot scale individual components independently — if one module is the bottleneck, the entire monolith must scale horizontally

**Recommendations:**
1. Size the initial EC2 fleet conservatively high (r6i.2xlarge, 3 instances) and use Reserved Instances at launch to lock in cost — do not start with a minimal fleet that needs emergency scaling
2. Set Auto Scaling max capacity at 6–8 instances with a 70% CPU scale-out trigger; brief Sofia's team on the launch delay
3. Monitor the monolith's database connection pool — Aurora has a connection limit per instance class; use RDS Proxy in front of Aurora to pool connections from the monolith and early Fargate services simultaneously

**RDS Proxy recommendation:** This is not in the current design but should be added. With both the EC2 monolith and growing Fargate services connecting to Aurora simultaneously during Phases 3–4, Aurora connection exhaustion is a realistic risk. RDS Proxy adds connection pooling and multiplexing at ~$0.015/vCPU-hour.

---

## 4. Aurora PostgreSQL — Write Throughput at Peak Load

### Assessment: AMBER

Aurora PostgreSQL Global Database provides read scaling globally (read replicas in each region) and strong write throughput (Aurora's storage engine is significantly faster than standard PostgreSQL). However:

- **All writes go to the primary instance in eu-west-1** — there is no write scaling in Aurora without architectural changes (sharding, CQRS pattern)
- During live events, if the monolith generates high write throughput (view counts, session updates, playback position tracking), the primary Aurora instance could become a bottleneck
- Aurora Serverless v2 (flagged for evaluation in Phase 4) would address variable write load via auto-scaling ACUs, but is not in Phase 1

**Recommendations:**
1. Identify which monolith write paths are high-frequency (playback position, view counts, session events) and evaluate whether these should be offloaded to ElastiCache (write-through) or SQS (async writes) early in Phase 3
2. Start Phase 1 with `db.r6g.2xlarge` (8 vCPU, 64 GB) to give headroom before ElastiCache offloading is in place
3. Enable Aurora Performance Insights in Phase 1 — this is the fastest way to identify write bottlenecks before they become incidents

---

## 5. ECS Fargate — Service Extraction Scaling

### Assessment: PASS

ECS Fargate auto-scales independently per service using Application Auto Scaling with target tracking on CPU utilisation or custom CloudWatch metrics. This is a significant improvement over the monolith's single Auto Scaling Group.

**Key design points to confirm with Sofia's team:**
- Each Fargate task definition needs a `cpu` and `memory` allocation — start with 0.5 vCPU / 1 GB for API services and scale from observed metrics
- Fargate cold start for a containerised Java service is 30–90 seconds depending on image size; for latency-sensitive services (auth, content catalogue), keep a minimum of 2 tasks running at all times
- Service Connect (ECS) or AWS App Mesh should be evaluated for service-to-service communication as the number of extracted services grows past 5 — without it, service discovery becomes a manual DNS management problem

---

## 6. SQS Synchronisation Queue — Eventual Consistency Risk

### Assessment: AMBER — requires explicit design

The SQS queue between the EC2 monolith and extracted Fargate services (for data synchronisation during Phases 3–4) introduces eventual consistency: a write to the monolith's PostgreSQL is not immediately visible to a Fargate service reading from Aurora via the replicated data.

**Scenarios where this matters:**
- A user updates their subscription status in the monolith; the content catalogue Fargate service reads the old subscription state from Aurora for up to N seconds (SQS processing delay)
- Playback authorisation (signed URL generation) reads from the auth service; if the auth service's view of subscription state lags, authorisation decisions may be stale

**Recommendations:**
1. For authorisation decisions (signed URL generation, entitlement checks), use synchronous database reads — do not route these through the SQS async path
2. Design an explicit SLA for SQS processing delay (target: < 2 seconds for subscription state updates) and monitor with CloudWatch queue depth metrics
3. Phase 3 service extraction sequencing should start with the lowest-coupling services (transcoding API) and defer auth and subscription services until the data synchronisation pattern is proven

---

## 7. Performance Bottleneck Summary

| Bottleneck | Phase Affected | Severity | Mitigation |
|------------|---------------|---------|------------|
| EC2 monolith scaling delay (2–5 min launch) | Phases 1–3 | MEDIUM | Pre-scale; r6i.2xlarge baseline fleet |
| Aurora write throughput at live event peak | Phases 1–4 | MEDIUM | RDS Proxy; Aurora Performance Insights; ElastiCache offload |
| SQS eventual consistency (auth/entitlement) | Phases 3–4 | MEDIUM | Synchronous DB reads for auth decisions |
| Aurora connection exhaustion (dual monolith + Fargate) | Phase 3 | MEDIUM | Add RDS Proxy to design |
| CloudFront cold-cache thundering herd at live event start | Phase 2+ | LOW-MEDIUM | CloudFront request collapsing; pre-warm via warm-up URLs |
| Fargate Java cold start (auth, catalogue) | Phase 3+ | LOW | Minimum 2 tasks always running |
| Single Origin Shield node for all APAC | Phase 2+ | LOW (scale-dependent) | Add ap-northeast-1 node if APAC > 40% |

---

## 8. Validated Scale Assessment — RESOLVED (2026-05-21)

Confirmed scale data from Sofia replaces all proxy assumptions:

| Metric | Proxy Assumption | Confirmed Value | Architecture Impact |
|--------|-----------------|-----------------|---------------------|
| Global subscribers | Mid-market | 8 million | No change |
| Monthly active users | Mid-market | 900,000 | No change |
| Peak concurrent viewers | 50,000–100,000 | **45,000** | Within proxy range ✓ |
| APAC peak concurrent | ~25–30% | **10,000 (22%)** | Single Singapore Origin Shield adequate ✓ |
| Content library | 10–50 TB | **6,000 titles** | No change |
| Transcoding volume | Mid-market | **~1 TB/day** | MediaConvert sizing confirmed ✓ |
| Monolith peak load | Mid-market | **1,200 req/sec** | RDS Proxy pool sizing manageable ✓ |
| PostgreSQL size | Mid-market | **600 GB** | db.r6g.xlarge appropriate ✓ |
| Redis size | Mid-market | **40 GB** | cache.r6g.large was too small — upgraded to cache.r6g.2xlarge (52 GB) |
| CDN hit ratio | Estimated | **85%** (goal: 95%) | Explicit cache policy design needed in Phase 2 |

### Key Findings from Validated Numbers

**Architecture holds at confirmed scale.** 45,000 peak concurrent is within the mid-market proxy range. No structural changes are required.

**Redis sizing required a fix.** The `cache.r6g.large` default (13 GB per node) could not hold the 40 GB dataset — each Multi-AZ node must hold a full copy. Updated to `cache.r6g.2xlarge` (52 GB) in `variables.tf`.

**APAC Origin Shield placement confirmed.** At 10,000 APAC peak (22% of total), a single Origin Shield node in ap-southeast-1 (Singapore) is appropriate. No second node needed.

**CDN cache hit ratio: 85% → 95% gap.** This requires explicit CloudFront cache policy design in Phase 2:
- Set long TTLs for video segment objects (24h–7d) — these never change after encoding
- Strip unnecessary headers from cache keys (User-Agent, Accept-Language) that cause unnecessary cache misses
- Use CloudFront Functions to normalise cache keys for signed URL parameters
- Origin Shield collapse of APAC misses will contribute ~3–5% hit ratio improvement
- Combined: 95% target is achievable in Phase 2 with deliberate cache policy design

**RDS Proxy connection pool sizing (1,200 req/sec monolith):**
- At 1,200 req/sec through the monolith, assuming 15–20% DB hit rate = ~180–240 DB queries/sec
- Aurora db.r6g.xlarge max connections: ~1,670; proxy using 80% = 1,336 available connections
- EC2 ASG (3 instances × 50 connection pool) = 150 connections; well within limits
- Connection pool is not the bottleneck at this scale ✓
