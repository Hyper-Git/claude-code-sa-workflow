# Gap Analysis: AuroraStream Entertainment

**Prepared:** 2026-05-19
**Based on:** Discovery meeting 2026-05-25

---

## BLOCKER Gaps

These gaps prevent progression to Phase 2 architecture design. Architecture options cannot be responsibly drafted until each is resolved.

---

### BLOCKER-1: RTO/RPO Targets Unknown

**What's missing:** No recovery time objective or recovery point objective has been defined for any system — neither the streaming platform nor the CMS.

**Why it blocks:** DR architecture cannot be designed without these numbers. An RTO of 15 minutes implies active-active or warm standby; an RTO of 4 hours implies a different cost/complexity profile entirely. Presenting architecture options without this is guesswork.

**Owner:** Elena Markovic to bring; Ravi Patel likely has input on acceptable data loss thresholds.

**Resolution path:** Ask in follow-up call — separately for streaming platform and CMS, as tolerances will likely differ (live streaming SLAs are more demanding than CMS).

---

### BLOCKER-2: Platform Scale Numbers Not Provided

**What's missing:** Peak concurrent streams, total active users, APAC user share, content library size (storage and throughput).

**Why it blocks:** APAC latency improvement is a primary mandate. CDN strategy, edge caching, and origin selection depend entirely on traffic volumes. Without scale data, any architecture recommendation is unvalidated. Cost modelling is also impossible.

**Owner:** Sofia Nguyen (engineering data) or Elena Markovic (business metrics).

**Resolution path:** Request in follow-up as specific numbers: "Peak concurrent streams during a live event," "APAC as a percentage of total traffic," "content library in TB."

---

### BLOCKER-3: Current Infrastructure Cost Baseline Not Disclosed

**What's missing:** Current monthly infrastructure spend, breakdown between live-event peaks and baseline, and ideally a breakdown by component (CDN, transcoding, origin).

**Why it blocks:** Elena's 25% reduction target is unmeasurable without a baseline. Any cost comparison in architecture options is a ratio without a numerator.

**Owner:** Elena Markovic (likely with finance input).

**Resolution path:** Ask in follow-up for current monthly cloud spend range — does not need to be exact, but even a ballpark (e.g., "$50K–$100K/month") allows architecture cost modelling to proceed.

---

### BLOCKER-4: On-Premises vs. Cloud Architecture Is Ambiguous

**What's missing:** Sofia described core systems as "on-prem," but Elena referenced a "cloud bill" that "swings wildly during live events." This is a contradiction.

**Why it blocks:** Migration strategy, data residency controls, and cost architecture are all shaped by whether the current state is fully on-prem, hybrid, or cloud-hosted with Sofia using "on-prem" loosely. The distinction matters enormously for sequencing.

**Owner:** Sofia Nguyen (clarify what is running where).

**Resolution path:** Ask directly: "When Sofia says 'on-prem,' which components are you referring to specifically? Is any part of the current stack already running in a cloud provider?"

---

## IMPORTANT Gaps

These gaps do not block starting architecture design but will materially shape the options and trade-offs presented.

---

### IMPORTANT-1: Cloud Provider Preference or Existing Contracts Not Established

**What's missing:** No cloud provider preference was expressed. No mention of existing Enterprise Discount Programme agreements, committed use, or vendor relationships.

**Recommended resolution path:** Ask the TAM (who attended the meeting) whether any account-level commercial relationships exist. Ask Elena directly in follow-up whether the company has a preferred cloud provider or existing commitments.

---

### IMPORTANT-2: Compliance Certifications Beyond GDPR Not Confirmed

**What's missing:** Only GDPR and EU data residency were explicitly mentioned. No discussion of PCI DSS (relevant if payment data flows through the platform), SOC 2, ISO 27001, or any streaming-specific regulations.

**Recommended resolution path:** Ask Ravi in follow-up: "Beyond GDPR and data residency, are there any certification requirements we need to design for — PCI, SOC 2, or industry-specific frameworks?"

---

### IMPORTANT-3: Integration Dependencies with Billing and Analytics Systems

**What's missing:** The SA raised this in the meeting; Elena agreed to provide information. We do not know whether billing and analytics are internal systems, third-party SaaS, or tightly coupled to the monolith. This affects migration sequencing.

**Recommended resolution path:** Elena to provide — already actioned as an open item from the meeting. Follow up with a specific ask in writing.

---

### IMPORTANT-4: Data Migration Sequencing Not Defined

**What's missing:** No discussion of which components migrate first, what the sequencing dependencies are, or whether the CMS can move independently of the streaming platform.

**Recommended resolution path:** Requires system dependency mapping, which Sofia is best placed to provide. Frame this as: "To design the migration phases, we need a rough map of which systems talk to which."

---

### IMPORTANT-5: Q4 Budget Timeline — Calendar vs. Fiscal Year

**What's missing:** Elena said "budget is tight until Q4." If this is calendar Q4 2026 (October–December), there is roughly a 5-month runway from today (2026-05-19) to position a proposal before budget opens. If it is fiscal Q4, the date could be entirely different.

**Recommended resolution path:** Verify in follow-up. Also clarify whether the expectation is that architecture must be *decided* or *deployed* by Q4 — these have very different implications for timeline.

---

### IMPORTANT-6: Decision Authority Model Is Three-Way with Veto Axes

**What's known now:** The meeting revealed that Elena (business outcomes), Ravi (security/compliance), and Sofia (team capacity) each hold what amount to veto positions on different dimensions. No single decision-maker was identified.

**Implication:** Architecture proposals must satisfy all three simultaneously. A proposal that is cost-optimal but opaque (Ravi veto), or technically elegant but migration-heavy (Sofia veto), will stall.

**Recommended resolution path:** In the follow-up or Gate 2A, explicitly confirm: "Who has final sign-off if Elena, Ravi, and Sofia have different views on the recommended option?"

---

## Nice-to-Have Gaps

These would strengthen the proposal but their absence does not block architecture or the follow-up conversation.

- **Preferred programming languages / frameworks on the engineering team** — relevant for tooling recommendations (IaC language choice, SDK preference).
- **Internal network topology** — useful if a hybrid architecture is designed, but secondary to the on-prem/cloud clarification above.
- **Content type breakdown** — live streaming vs. on-demand VoD vs. downloads. Affects CDN and transcoding architecture specifically.
- **TAM meeting debrief** — the TAM attended but no TAM intelligence was captured in the notes. A debrief with the TAM before the follow-up call could surface internal context not available in the meeting.

---

## Recommended Follow-Up Questions

These are the highest-value questions to ask in the follow-up call, ordered by priority:

1. **Scale:** "To size the APAC performance solution, I need three numbers: peak concurrent streams during a live event, the percentage of that traffic from APAC, and your current content library size in TB. Can Sofia's team pull those?"
2. **RTO/RPO:** "For DR design, what's the maximum downtime you can tolerate for the streaming platform during an outage — and separately, what about the CMS? And how much data loss is acceptable in the worst case?"
3. **On-prem vs. cloud clarification:** "Sofia, when you described the architecture as on-prem — is the core Java monolith and database running in your own data centre, or is any of it hosted in a cloud provider? Elena mentioned the cloud bill, so I want to make sure I understand where each component lives today."
4. **Cost baseline:** "To validate the 25% reduction target, even a ballpark on current monthly infrastructure spend would help — we don't need an exact figure, just enough to anchor the cost comparison."
5. **Q4 clarification:** "When you said budget opens in Q4 — is that calendar Q4 (October) or fiscal Q4? And are you expecting the architecture to be deployed by then, or just decided so it can be funded?"
