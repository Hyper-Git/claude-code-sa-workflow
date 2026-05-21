# Discovery Questions: AuroraStream Entertainment
**Prepared:** 2026-05-19  **Meeting:** Week of 2026-05-25
**Status:** DRAFT — pending SA review and approval before use

> Every question is tagged with the primary stakeholder, prioritized HIGH or MEDIUM, and accompanied by one follow-up probe. HIGH priority questions must be asked in every scenario; MEDIUM can be deprioritized if time is short.

---

## Category 1 — Strategic / Business (5 questions)

### Q1.1 — Budget Envelope
**Stakeholder:** Elena Markovic (CTO)
**Priority:** HIGH

**Question:**
"To make sure we're scoping this engagement to something you can actually act on — what does success look like as a number for you? For example, a target reduction in run-rate cloud spend, a cap on peak-event cost, or a cost-per-stream benchmark you're trying to hit?"

**Why this framing:** Elena thinks in outcomes and unit economics, not budget lines. Asking for a "budget" sounds procurement-focused; asking for a success number invites her to frame it as an outcome she owns, which also surfaces the actual financial envelope.

**Follow-up probe:** "And is there a hard ceiling on annual cloud spend that this architecture needs to stay under, regardless of growth — for example, a board-approved envelope?"

---

### Q1.2 — Strategic Trigger
**Stakeholder:** Elena Markovic (CTO)
**Priority:** HIGH

**Question:**
"What triggered this modernization conversation now? Is there a specific event — a contract renewal, a platform outage, a regulatory deadline, or a board-level mandate — that's creating urgency?"

**Follow-up probe:** "Is there a date by which this needs to be in a materially better place — even if not fully modernized?"

---

### Q1.3 — Business Model Clarity
**Stakeholder:** Elena Markovic (CTO)
**Priority:** MEDIUM

**Question:**
"Can you walk us through your primary revenue streams — pure subscription, ad-supported tier, transactional, B2B licensing, or a mix?"

**Follow-up probe:** "Do you have live events as a revenue line — sports rights, concerts, premieres — or is your traffic pattern primarily on-demand with occasional spikes?"

---

### Q1.4 — Success Ownership
**Stakeholder:** Elena Markovic (CTO) / All
**Priority:** HIGH

**Question:**
"When this engagement concludes and we're looking back at whether it succeeded — who in this room is the primary judge, and what would have had to be true for you to call it a win?"

**Follow-up probe:** "Are Elena, Ravi, and Sofia all aligned on that definition, or do you have different success criteria from different parts of the business?"

---

### Q1.5 — Cloud Provider Positioning
**Stakeholder:** Elena Markovic (CTO)
**Priority:** MEDIUM

**Question:**
"Do you have an existing relationship with a cloud provider — AWS, Azure, GCP — or any contractual commitments that constrain where we go?"

**Follow-up probe:** "Is there an Enterprise Discount Program, reserved capacity, or EDP in place that affects which services are cost-effective to use?"

---

## Category 2 — Technical / Operational (5 questions)

### Q2.1 — Scale: Peak Concurrency and Library Size
**Stakeholder:** Sofia Nguyen (Engineering Lead)
**Priority:** HIGH

**Question:**
"What does your peak look like in concrete terms — maximum concurrent streams, monthly active users, and roughly how large is the content library in hours of content?"

**Follow-up probe:** "What was the worst streaming event you've had in the last 12 months — what happened, and what did the infrastructure do under that load?"

---

### Q2.2 — Transcoding Pipeline
**Stakeholder:** Sofia Nguyen (Engineering Lead)
**Priority:** HIGH

**Question:**
"Tell me about the transcoding pipeline — what did you build it on, what formats and bitrate ladders are you outputting today, and what does it cost you to run per hour of content processed?"

**Follow-up probe:** "Are there specific reasons the custom pipeline exists — codec requirements, DRM integration, or business logic — that a managed service couldn't handle, or was it built that way because managed options didn't exist at the time?"

---

### Q2.3 — APAC CDN Situation
**Stakeholder:** Sofia Nguyen (Engineering Lead)
**Priority:** HIGH

**Question:**
"You mentioned CDN performance issues in APAC — can you describe what that looks like from a user perspective and from a metrics perspective? What markets are worst affected?"

**Follow-up probe:** "Is this a CDN coverage problem, a last-mile problem, a lack of Origin Shield, or something in your origin stack that becomes visible under APAC latency conditions?"

---

### Q2.4 — Current Infrastructure Cost Baseline
**Stakeholder:** Elena Markovic (CTO) / Sofia Nguyen (Engineering Lead)
**Priority:** HIGH

**Question:**
"What is your current total infrastructure cost — on-prem hardware, colocation, CDN, and any cloud spend combined — on a monthly basis? Even a rough order of magnitude helps us frame what 'better' looks like."

**Follow-up probe:** "Do you have visibility into cost by component — for example, what percentage is CDN delivery vs. compute vs. storage — or is it currently a single opaque number?"

---

### Q2.5 — DR and Incident History
**Stakeholder:** Sofia Nguyen (Engineering Lead)
**Priority:** MEDIUM

**Question:**
"You mentioned no formal DR strategy is in place. Has that resulted in any actual incidents — unplanned downtime, data loss events, or SLA breaches — in the past 18 months?"

**Follow-up probe:** "What's your current RTO and RPO in practice — not what's documented, but what you've actually experienced when things go wrong?"

---

## Category 3 — Success Metrics (3 questions)

### Q3.1 — Cost Reduction Target
**Stakeholder:** Elena Markovic (CTO)
**Priority:** HIGH

**Question:**
"If we solve the cost predictability problem — what does that look like as a metric? Is it a maximum monthly spend ceiling, a reduction in cost-per-stream, or something else?"

**Follow-up probe:** "Is there a specific number your board or finance team has put on the table, or is this more directional at this stage?"

---

### Q3.2 — Performance / QoE Targets
**Stakeholder:** Sofia Nguyen (Engineering Lead) / Elena Markovic (CTO)
**Priority:** MEDIUM

**Question:**
"What are your current SLAs for stream start time, buffering ratio, and uptime — and how far off are you from those targets today, especially in APAC?"

**Follow-up probe:** "Is there a specific QoE metric that, if you hit it, would represent a clear win you could report publicly or to the board?"

---

### Q3.3 — Team Health Metric
**Stakeholder:** Sofia Nguyen (Engineering Lead)
**Priority:** MEDIUM

**Question:**
"From your team's perspective — what would 'modernization success' look like for the engineering org? Is there a measure of reduced toil, faster deployment cycles, or team capacity recovered that would signal things are working?"

**Follow-up probe:** "How much engineering time per week is currently spent on pure operational maintenance vs. building new capabilities?"

---

## Category 4 — Constraints (3 questions)

### Q4.1 — Timeline / Hard Deadlines
**Stakeholder:** Elena Markovic (CTO)
**Priority:** HIGH

**Question:**
"Are there any hard deadlines attached to this work — a contract renewal date, a regulatory deadline, a live event you need the new infrastructure to be ready for?"

**Follow-up probe:** "If there's no hard deadline, what would make you decide this is taking too long and reprioritize?"

---

### Q4.2 — Team Skills and Change Capacity
**Stakeholder:** Sofia Nguyen (Engineering Lead)
**Priority:** HIGH

**Question:**
"Beyond the capacity constraint, where are the skill gaps on the team that would most affect delivery? For example, no one with IaC experience, limited cloud-native background, or thin knowledge of the compliance controls needed for GDPR?"

**Follow-up probe:** "Is the team open to learning new tooling as part of this engagement, or do you need any new stack to be operationally transparent to keep delivery risk low?"

---

### Q4.3 — Decision-Making Process
**Stakeholder:** All
**Priority:** HIGH

**Question:**
"When this engagement produces an architecture recommendation — who needs to sign off, and in what order? Is Elena the final decision-maker, or does Ravi's compliance review have to complete first?"

**Follow-up probe:** "Have you had previous technology decisions where Elena and Ravi had different views on the right call — and if so, how was that resolved?"

---

## Category 5 — Risk and Change Management (3 questions)

### Q5.1 — The Previous Failed Migration
**Stakeholder:** Dr. Ravi Patel (CISO)
**Priority:** HIGH

**Question:**
"You mentioned a previous cloud migration that ran into data residency issues. Without dwelling on it, can you help me understand what specifically went wrong — was it a technical control that wasn't implemented, a compliance review that came too late, or a vendor commitment that wasn't kept?"

**Follow-up probe:** "What would have had to be true in that engagement for you to have felt confident about data residency before go-live — and do those conditions exist today?"

---

### Q5.2 — Compliance Posture and Audit Status
**Stakeholder:** Dr. Ravi Patel (CISO)
**Priority:** HIGH

**Question:**
"Where does AuroraStream's GDPR compliance program currently stand — are you audit-ready today, or are there known gaps that need to be addressed as part of or before this migration?"

**Follow-up probe:** "Are there any regulatory timelines — a GDPR supervisory authority review, a DSAR backlog, or a NIS2 compliance deadline — that add urgency to getting the architecture right quickly?"

---

### Q5.3 — Big-Bang vs. Phased Migration Appetite
**Stakeholder:** Sofia Nguyen (Engineering Lead) / Elena Markovic (CTO)
**Priority:** HIGH

**Question:**
"When you picture how this migration happens — do you see a phased approach where we migrate component by component over 12–18 months, or is there pressure to do a more significant cutover on a shorter timeline?"

**Follow-up probe:** "Is there a component of the existing stack — the transcoding pipeline, the CDN configuration, the database — that you'd most want to migrate first because it's causing the most pain today?"

---

## Blind-Spot Gap Questions (up to 3)

### BG1 — Licensing and DRM Architecture
**Stakeholder:** Sofia Nguyen (Engineering Lead) / Dr. Ravi Patel (CISO)
**Priority:** MEDIUM

**Question:**
"How is content licensing and DRM handled today — do you have content that is geo-restricted by licensing agreement, and how are those restrictions enforced technically?"

**Why this is a gap:** DRM and geo-restriction architecture affect CDN configuration, token authentication design, and data flows in ways that are easy to miss until late in the engagement. A CDN architecture that doesn't respect licensing geo-windows creates a legal liability separate from GDPR.

**Follow-up probe:** "Is ad insertion (SSAI/CSAI) in scope, either now or on the roadmap — and does your current pipeline support it?"

---

### BG2 — Data Classification and PII Inventory
**Stakeholder:** Dr. Ravi Patel (CISO)
**Priority:** HIGH

**Question:**
"Do you have a current data classification inventory — specifically, do you know exactly what personal data you hold, where it lives in your current stack (database, logs, CDN access logs, analytics), and which of those stores are in scope for GDPR transfer restrictions?"

**Why this is a gap:** The APAC delivery improvement and GDPR compliance goals can only be reconciled once there is a clear map of which data stores contain PII and which are purely operational/stateless. Without this inventory, any architecture proposal risks leaving a compliance gap.

**Follow-up probe:** "Are CDN access logs, video analytics, or user behavior data currently stored in APAC-region systems — or does all data flow back to EU storage?"

---

### BG3 — Build vs. Buy Philosophy
**Stakeholder:** Elena Markovic (CTO) / Sofia Nguyen (Engineering Lead)
**Priority:** MEDIUM

**Question:**
"AuroraStream built its own transcoding pipeline and has run much of the stack custom. Is there a philosophical preference for building and owning core infrastructure, or is the team open to managed services where they reduce operational overhead — even if it means some vendor dependency?"

**Why this is a gap:** The answer fundamentally shapes the architecture options. A team that distrusts managed services will not successfully operate MediaLive/MediaPackage even if it is the right technical choice. Surfacing this early prevents designing around a constraint that hasn't been stated.

**Follow-up probe:** "Are there specific services or components where you'd never want to be dependent on a single vendor — and others where managed services would be a relief?"

---

## Question Priority Summary

| # | Category | Priority | Primary Stakeholder |
|---|----------|----------|---------------------|
| Q1.1 | Budget envelope (framed as success metric) | HIGH | Elena |
| Q1.2 | Strategic trigger / urgency | HIGH | Elena |
| Q1.3 | Business model / revenue streams | MEDIUM | Elena |
| Q1.4 | Success ownership and alignment | HIGH | All |
| Q1.5 | Cloud provider positioning | MEDIUM | Elena |
| Q2.1 | Scale: peak concurrency and library | HIGH | Sofia |
| Q2.2 | Transcoding pipeline details | HIGH | Sofia |
| Q2.3 | APAC CDN root cause | HIGH | Sofia |
| Q2.4 | Current infrastructure cost baseline | HIGH | Elena / Sofia |
| Q2.5 | DR and incident history | MEDIUM | Sofia |
| Q3.1 | Cost reduction target as metric | HIGH | Elena |
| Q3.2 | Performance / QoE targets | MEDIUM | Sofia / Elena |
| Q3.3 | Team health metric | MEDIUM | Sofia |
| Q4.1 | Timeline / hard deadlines | HIGH | Elena |
| Q4.2 | Team skills and change capacity | HIGH | Sofia |
| Q4.3 | Decision-making process | HIGH | All |
| Q5.1 | Previous failed migration details | HIGH | Dr. Patel |
| Q5.2 | Compliance posture and audit status | HIGH | Dr. Patel |
| Q5.3 | Big-bang vs. phased migration appetite | HIGH | Sofia / Elena |
| BG1 | DRM and content licensing architecture | MEDIUM | Sofia / Dr. Patel |
| BG2 | Data classification and PII inventory | HIGH | Dr. Patel |
| BG3 | Build vs. buy philosophy | MEDIUM | Elena / Sofia |
