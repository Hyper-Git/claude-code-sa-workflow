# Follow-Up: AuroraStream Entertainment

**Send to:** Elena Markovic, Dr. Ravi Patel, Sofia Nguyen
**Suggested send date:** 2026-05-26

---

Elena, Ravi, Sofia —

Thank you for the time yesterday. The conversation was genuinely useful — I came in with assumptions about where the pain was concentrated, and I left with a much sharper picture. A few things in particular stuck with me: the combination of cost unpredictability during live events (and the board visibility that creates), the EU residency requirement that has real history behind it, and Sofia's point about every release feeling like a gamble. Those three threads are going to shape everything we recommend.

Before we can put architecture options in front of you, there are three things I need your help to pin down:

**1. Scale during a live event.**
To design the APAC latency solution and size the infrastructure correctly, I need to understand peak load: how many concurrent streams does a major live event generate, what share of that traffic originates from APAC, and roughly how large is your content library today? Sofia, this is probably most accessible from your side — even order-of-magnitude numbers are enough to get started.

**2. Recovery tolerances — streaming platform and CMS, separately.**
Ravi and Elena, you both flagged the absence of a DR strategy. To design something meaningful rather than just "add backups," I need to understand what an outage actually costs you. Concretely: if the streaming platform went down during a live event, how long before that becomes a serious business problem — hours, or minutes? And separately, how much data loss could you absorb in the worst case? The CMS likely has a different tolerance to the live streaming side, so it helps to have both.

**3. Budget framing — one clarification.**
Elena, you mentioned budget is tight until Q4. Two quick things: are you referring to calendar Q4 (October) or fiscal Q4? And when it opens — is the expectation that the architecture is *deployed* by then, or *decided and funded* so it can start? That changes the timeline I'll build to.

On your closing requests: Ravi, I'll include explicit security assumptions in every option we present — not buried in appendices, front and centre. Sofia, same for timelines — even preliminary ones. I won't hand you a proposal without giving you a sense of what the ask on your team looks like and when.

Looking forward to the follow-up call. Happy to work around your schedules.

---

## Action Items — SA

1. Debrief with TAM on any account-level intelligence not surfaced in the meeting | Due: 2026-05-27 | Priority: HIGH
2. Draft preliminary architecture option framing (pending scale/RTO answers) | Due: 2026-05-30 | Priority: MED
3. Research AWS EU-region CDN and data residency options to prepare for follow-up | Due: 2026-05-28 | Priority: HIGH
4. Confirm with TAM whether any existing cloud provider commercial relationship or EDP exists for AuroraStream | Due: 2026-05-27 | Priority: HIGH

---

## Action Items — Customer

1. Provide peak concurrent stream count, APAC traffic share, and content library size | Owner: Sofia Nguyen | Due: 2026-05-30 (suggested)
2. Provide RTO/RPO targets for streaming platform and CMS separately | Owner: Elena Markovic + Dr. Ravi Patel | Due: 2026-05-30 (suggested)
3. Clarify Q4 budget — calendar vs. fiscal year, and deployed vs. decided | Owner: Elena Markovic | Due: 2026-05-27 (suggested — quick async reply)
4. Provide current monthly infrastructure cost baseline (range acceptable) | Owner: Elena Markovic | Due: 2026-05-30 (suggested)
5. Provide integration dependency overview for billing and analytics systems | Owner: Elena Markovic (agreed in meeting) | Due: 2026-05-30 (suggested)
6. Confirm compliance certification requirements beyond GDPR (PCI, SOC 2, ISO 27001?) | Owner: Dr. Ravi Patel | Due: 2026-05-30 (suggested)
