# Project Context: AuroraStream Entertainment

> This is the living document for this engagement. It is read by every agent and updated at every gate.
> Do not delete sections — add to them. Accumulated context is what makes later phases sharper.

---

## Engagement Basics

| Field | Value |
|-------|-------|
| Company | AuroraStream Entertainment |
| Industry | Global Streaming Media & Digital Content Delivery |
| Meeting Date | Week of 2026-05-25 |
| Meeting Duration | ~3 days |
| Meeting Format | TBD |
| Internal Account Owner | Unknown |
| Engagement Start | 2026-05-19 |

---

## Stakeholders

### Elena Markovic — CTO
- **Top concern / mandate:** Cost predictability. "We can't afford another runaway cloud bill." Wants modernization tied to measurable business outcomes.
- **What keeps them up at night:** Unpredictable cloud spend, especially during peak streaming events.
- **Decision-making style:** Outcome-driven, data-driven
- **Known risk factors:** Will reject proposals that can't demonstrate clear ROI or cost controls.
- **Relationship history:** New contact

### Dr. Ravi Patel — CISO
- **Top concern / mandate:** EU data residency. "No customer data leaves the EU without explicit controls."
- **What keeps them up at night:** Compliance violations, data sovereignty breaches.
- **Decision-making style:** Risk-averse, compliance-first
- **Known risk factors:** Extremely risk-averse. Previously burned by a cloud migration that mishandled data residency — will be a hard blocker on any proposal that doesn't address this explicitly.
- **Relationship history:** New contact / skeptic

### Sofia Nguyen — Engineering Lead
- **Top concern / mandate:** Team capacity. "We can't take on a migration that doubles our workload."
- **What keeps them up at night:** Being handed an ambitious architecture with no runway or support to deliver it.
- **Decision-making style:** Pragmatic, workload-conscious
- **Known risk factors:** Team of 12, stretched thin. Will push back on complexity or big-bang migrations.
- **Relationship history:** New contact

---

## Known Constraints

### Technical
- Existing systems: Legacy Java monolith running on-prem; custom-built transcoding pipeline; PostgreSQL + Redis; manual CI/CD; no IaC
- Team skills / gaps: 12-person engineering team, capacity-constrained; no IaC experience assumed
- Preferred technologies: Unknown
- Technologies to avoid: Unknown
- Pain points: CDN performance issues in APAC; latency spikes during live events; fragmented logging and monitoring; high operational overhead; no DR strategy; cost overruns during peak streaming periods

### Business
- Budget range / pressure: **UNKNOWN — critical gap to resolve in first meeting**
- Timeline / deadline: Engagement week of 2026-05-25
- Risk tolerance: Conservative (driven by CISO risk profile)
- Compliance requirements: GDPR; EU data residency controls required

### Organisational
- Team size: 12 engineers (Sofia Nguyen's team)
- Change management capacity: Low — team is stretched thin
- Previous failed projects: Previous cloud migration mishandled data residency (CISO burned by this)

---

## What We Don't Know Yet

<!-- Explicit gaps before research starts — updated at every gate -->
<!-- Legend: [x] = resolved, [~] = partially resolved, [ ] = still open -->

- [~] Budget range — PARTIAL: "tight until Q4" is a timeline signal (Q4 2026), but no dollar figure provided. [VERIFY: calendar vs. fiscal Q4; deployed vs. decided by then.]
- [ ] Preferred cloud provider(s) or any contractual lock-in — not raised in meeting; TAM debrief may surface this
- [x] Scale: active users, peak concurrent streams, content library size — RESOLVED 2026-05-21: 8M subscribers, 900k MAU, 45k peak concurrent, 10k APAC peak, 6k titles, 1 TB/day transcoding
- [x] Current infrastructure cost baseline — RESOLVED 2026-05-21: $185k/month total. Breakdown: $70k on-prem hardware/colo/networking, $95k cloud compute/storage/egress, $20k licenses/monitoring/support.
- [x] PCI DSS scope — RESOLVED 2026-05-21: third-party processor; no raw card data internal; Customer Account Portal (tokenized only); SAQ-A-EP scope; no CDE isolation required
- [~] Timeline for any hard deadline — PARTIAL: Q4 budget opening is a soft deadline; no hard regulatory or contract deadline identified
- [~] Internal account owner / TAM intelligence — TAM attended the meeting; debrief not yet captured; SA action item to debrief TAM by 2026-05-27
- [x] RTO/RPO targets — RESOLVED 2026-05-21: Tier 1 (Streaming) RTO 60 min / RPO 5 min; Tier 2 (CMS) RTO 4h / RPO 15 min; Tier 3 (Internal) RTO 24h / RPO 4h. GAP: Tier 1 RPO 5 min not met for eu-west-1 region failure until Phase 4. Mitigated by Aurora cross-region snapshot copy from Phase 1.
- [ ] Data migration sequencing and integration dependencies (billing, analytics) — SA raised in meeting; Elena agreed to provide; IMPORTANT for migration design; still outstanding
- [x] On-prem vs. cloud topology — FULLY RESOLVED 2026-05-21: 70% on-prem / 30% cloud. ON-PREM: monolith, PostgreSQL, Redis, transcoding pipeline. ALREADY IN AWS eu-west-1 (Ireland): authentication, analytics, customer portal — same region as migration target, no GDPR issue, no cross-region latency concern. Target: hybrid during migration, fully cloud by end of 2027.
- [~] Final decision authority — PARTIAL: three-way with veto axes (Elena/Ravi/Sofia); who breaks a tie is still unconfirmed

---

## Internal Partner Intelligence

> What the TAM / CSM / AE knows that won't appear in a web search

- No internal partner identified yet — follow up before meeting week.

---

## Phase 1 Gate Status

| Gate | Status | Date | Notes |
|------|--------|------|-------|
| 1A — Company brief reviewed | APPROVED | 2026-05-19 | No internal intel to add; industry proxy brief accepted |
| 1B — Questions approved | APPROVED | 2026-05-19 | 22 questions finalized; no modifications requested |
| 1C — Post-meeting processing | COMPLETE | 2026-05-19 | meeting-summary.md, requirements.md, gap-analysis.md, follow-up.md written; project-context.md updated |

---

## Meeting Log

<!-- Added after each meeting by the discovery agent -->

### Meeting 1 — Week of 2026-05-25

**Attendees:** Elena Markovic (CTO), Dr. Ravi Patel (CISO), Sofia Nguyen (Engineering Lead), SA, TAM

**Learnings:**
- Budget has a timeline signal: Elena said "tight until Q4" — interpreted as calendar Q4 2026 (October). This means ~5 months of runway to get a proposal decided and funded. [VERIFY: calendar vs. fiscal Q4.]
- EU data residency is not just a compliance requirement — there is a prior incident with another provider that eroded internal trust. This is politically loaded. Any proposal must address residency with specificity, not generality.
- The monolith is on-premises (Java, PostgreSQL, Redis), but Elena referenced a "cloud bill" that swings during live events. At minimum a hybrid arrangement exists — likely CDN and/or transcoding is already in the cloud while the core is on-prem. [VERIFY in follow-up.]
- Team capacity is a hard constraint: 12 engineers, ~30% available for modernisation. This rules out big-bang migrations and high-complexity operational models.
- No DR strategy exists at all — not degraded, entirely absent. Both Ravi and Sofia flagged this.
- Sofia described deployments as "a gamble" — risk profile of current CI/CD process is high.
- Ravi explicitly requires audit visibility — "no black-box services." This constrains managed service selection.
- RTO/RPO targets are unknown — this is a BLOCKER for DR architecture.
- Scale numbers (peak concurrent streams, APAC share, content library) were not provided — BLOCKER for sizing.

**Decisions made:**
- Follow-up meeting agreed to (Elena: "Let's schedule a follow-up").
- SA to include explicit security assumptions in proposals (Ravi request, agreed).
- SA to include rough timelines in proposals (Sofia request, agreed).
- SA owns: RTO/RPO question, data migration sequencing, billing/analytics integration dependencies — Elena agreed to provide answers.

**What changed from what we assumed:**
- Budget was flagged as "UNKNOWN — critical gap" pre-meeting. Now partially resolved: we know it's constrained until Q4 (no number, but a timeline). Still need the actual range.
- CISO risk posture was predicted as conservative. Confirmed — and now understood to be *historically motivated* by a real incident. More entrenched than assumed.
- Engineering capacity constraint was anticipated. Confirmed at ~30% — consistent with pre-meeting assumption.
- No pre-meeting assumption was made about DR. Now confirmed entirely absent.
- Pre-meeting framing assumed the architecture was on-prem. Cloud spend reference from Elena suggests hybrid reality. [VERIFY.]
- Decision authority was listed as an open question. Now partially resolved: it is three-way with veto axes across Elena (outcomes), Ravi (security/compliance), and Sofia (workload). No single final decision-maker confirmed.

---

## Architecture Decisions

| Decision | Choice | Rationale |
|----------|--------|-----------|
| Architecture option | Option B — Balanced (Strangler-Fig + ECS Fargate) | Fits 30% team capacity, delivers 90-day Phase 1 wins before Q4, EU data residency enforced from day one via Aurora Global Database, Fargate avoids EKS complexity |
| Gate 2A approved | 2026-05-19 | SA selected Option B; proceeding to diagram, ADRs, IaC, and summary |
| Gate 2B — Full package ready | 2026-05-19 | All Phase 2 artifacts complete: diagram, 7 ADRs, Phase 1 Terraform, architecture summary. SA reviewed and approved. |
| Gate 3 — Validation complete | 2026-05-21 | All 5 validation reports written: security, scalability, cost, CTO Q&A, regional risk. Two architecture changes approved: WAF moved to Phase 2; RDS Proxy added to Phase 1. All blockers resolved. One open sub-question: region of existing AWS services (auth/analytics/portal). |
| Cost & topology data received | 2026-05-21 | $185k/month baseline confirmed. 70/30 on-prem/cloud split confirmed. Auth, analytics, portal already in AWS. Phase 3 scope reduced (auth extraction no longer needed). ROI target revised: 60–80% reduction achievable in steady state vs 25% board target. |

---

## Open Questions (Carry-Forward)

<!-- Updated at every gate — resolved questions get checked off -->
<!-- Post-Meeting 1 update: 2026-05-19 -->

- [~] What is the budget envelope? — PARTIAL: "tight until Q4" with no number. Q4 timeline signal noted. [VERIFY: calendar vs. fiscal; deployed vs. decided. Customer action item outstanding.]
- [~] Who owns the final architecture decision — Elena, Dr. Patel, or consensus? — PARTIAL: three-way with veto axes confirmed (Elena = cost/outcomes, Ravi = security/compliance veto, Sofia = workload veto). Who breaks a tie is unresolved. Follow up explicitly before Gate 2A.
- [ ] Is there appetite for a phased migration vs. lift-and-shift? — not directly asked; Sofia's workload constraint and monolith brittleness strongly imply phased is the only viable approach, but explicit confirmation needed. [ASSUMPTION: phased migration required — verify in follow-up.]
- [ ] What are RTO/RPO targets for streaming platform and CMS? — BLOCKER. Customer actioned.
- [ ] What are peak concurrent streams, APAC traffic share, content library size? — BLOCKER. Customer actioned (Sofia).
- [ ] What is the current monthly infrastructure cost baseline? — BLOCKER for ROI modelling. Customer actioned (Elena).
- [ ] Is the current stack on-prem, hybrid, or cloud? What is the actual topology? — BLOCKER (ambiguous from meeting). Follow-up question issued.
- [ ] What compliance certifications beyond GDPR are required (PCI, SOC 2, ISO 27001)? — IMPORTANT. Follow-up question issued to Ravi.
- [ ] What are the integration dependencies of the monolith with billing and analytics? — IMPORTANT. Elena agreed to provide in meeting.
