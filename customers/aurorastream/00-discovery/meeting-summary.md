# Meeting Summary: AuroraStream Entertainment

**Date:** 2026-05-25 (week of)
**Attendees:** Elena Markovic (CTO), Dr. Ravi Patel (CISO), Sofia Nguyen (Engineering Lead), SA, TAM
**Purpose:** Initial discovery

---

## Key Discussion Points

### Business Drivers (raised by Elena Markovic, CTO)

Elena opened with three explicit mandates for the quarter:
1. **Cost reduction** — target of at least 25% reduction in infrastructure costs. When pressed, she clarified that *predictability* is as important as reduction: "Our current cloud bill swings wildly during live events. The board hates surprises."
2. **APAC streaming performance** — latency during live events is the most complained-about issue, with APAC users affected most severely.
3. **Modernize the legacy content-management system** — described as actively slowing the business down.

### Security & Compliance (raised by Dr. Ravi Patel, CISO)

Ravi's primary concern is EU data residency as the company expands deeper into Europe. He referenced a previous incident with another provider that "eroded trust internally" — making this a politically charged topic, not only a technical one. He confirmed that encryption, residency controls, and auditability are non-negotiable. He also explicitly called out a need for transparency: "I need visibility. No black-box services."

### Engineering Capacity & Technical Debt (raised by Sofia Nguyen, Engineering Lead)

Sofia described a team of 12 engineers, with realistically only ~30% of capacity available for modernization work. The remaining 70% is consumed keeping the current platform running. She characterised the monolith as brittle: "Every change risks breaking something unexpected." Every deployment is described as a risk event. She expressed a clear need for a system the team "can actually maintain without burnout."

### Current Architecture State (Sofia, corroborated by Ravi)

- Java monolith, on-premises
- PostgreSQL + Redis for data/caching
- Custom transcoding pipeline
- Manual deployments, no IaC
- Fragmented logging
- No formal DR strategy — only backups

[VERIFY: Sofia described core systems as "on-prem," but Elena referenced a "cloud bill" that swings during live events. This implies at minimum a hybrid arrangement — likely cloud CDN or transcoding alongside on-prem core — or that "on-prem" is used loosely. Clarify in follow-up.]

### Constraints (all three stakeholders)

- **Budget:** "Tight until Q4" (Elena). [ASSUMPTION: This refers to calendar Q4 2026, i.e., October–December. If fiscal Q4, the opening date differs. Verify.]
- **Data residency:** No customer data out of EU without explicit controls (Ravi — hard line).
- **Migration risk:** Cannot accept a migration that doubles team workload (Sofia).

---

## Decisions Made

No formal architecture decisions were made in this meeting. The session was exploratory/discovery. The following were directionally agreed:

- A follow-up meeting will be scheduled (Elena: "We can get you that. Let's schedule a follow-up.")
- SA to prepare explicit security assumptions in any proposal (Ravi request)
- SA to include rough timelines even if preliminary (Sofia request)

---

## Concerns & Objections Raised

| Concern | Who Raised | Severity |
|--------|-----------|---------|
| Cost predictability — board pressure during live events | Elena Markovic | HIGH |
| EU data residency — historical incident with previous provider, internal trust at stake | Dr. Ravi Patel | CRITICAL |
| No opaque/black-box services — CISO requires audit visibility | Dr. Ravi Patel | HIGH |
| Team capacity — only ~30% available for modernization | Sofia Nguyen | HIGH |
| Deployment risk from monolith brittleness | Sofia Nguyen | HIGH |
| No DR strategy | Dr. Ravi Patel + Sofia Nguyen | HIGH |
| APAC latency during live events | Elena Markovic | HIGH |
