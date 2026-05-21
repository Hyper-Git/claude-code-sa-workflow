# Stakeholder Map: AuroraStream Entertainment
**Prepared:** 2026-05-19  **For internal use only — do not share with customer**

---

## Elena Markovic — CTO

### Stated Concern
"We can't afford another runaway cloud bill." Wants modernization tied to measurable business outcomes.

### Likely Hidden / Underlying Concern
Elena's mandate is not primarily about cloud billing — it is about **board accountability**. A CTO who has experienced cost overruns is under pressure to demonstrate that modernization investments produce visible, reportable results. The deeper fear is not the bill itself; it is **being unable to justify spend to her board or CEO** when the bill arrives. She also likely owns the business case for this engagement, which means a proposal she can't defend with numbers is a proposal she will reject even if she likes it technically.

Secondary hidden concern: **talent retention and engineering velocity**. A stretched team on aging infrastructure signals risk to her engineering roadmap. Cost predictability and team capacity are two sides of the same coin for a CTO managing growth.

### Top 3 Predicted Objections
1. "Show me the ROI before we go further." — Will want cost modeling and measurable KPIs (cost-per-stream, CDN cost reduction %, encoding savings) attached to any proposal before committing.
2. "How do we prevent another cost spike during a live event?" — Will push hard on spending controls, AWS Budgets alerts, reserved capacity strategy, and autoscaling guardrails before approving a move to managed cloud services.
3. "What does this do to our timeline for [other roadmap items]?" — Will resist proposals that consume the full engineering capacity, blocking other strategic initiatives.

### Language They Think In
Outcomes, unit economics, business metrics, ROI, velocity, headroom, roadmap. Will respond well to cost-per-stream benchmarks, % reduction in operational overhead, and time-to-value framing. Avoids deep technical architecture detail — wants the executive summary version with numbers attached.

### Influence / Decision Authority
Primary budget decision-maker and likely final approver. Her sign-off is necessary even if Dr. Patel has veto power on compliance.

---

## Dr. Ravi Patel — CISO

### Stated Concern
"No customer data leaves the EU without explicit controls." Compliance-first, previously burned by a migration that mishandled data residency.

### Likely Hidden / Underlying Concern
The previous failed migration is not just a professional scar — it is a **personal liability event**. If a data residency violation occurred under his watch, Dr. Patel is acutely aware that the CISO is the named responsible party in a GDPR enforcement action. His conservatism is rational risk management, not obstruction. The underlying concern is: **"Will I be personally accountable if this goes wrong again?"**

He is also likely operating with **incomplete trust in the engineering team's compliance awareness**. If the prior migration failed on data residency, it may have been because compliance requirements were added late or not properly translated into technical controls. He will want to be involved early and formally, not consulted after architecture decisions are made.

Secondary concern: **audit readiness**. He needs to be able to demonstrate to regulators (and potentially the board/CEO) that controls are documented, tested, and enforceable — not just promised.

### Top 3 Predicted Objections
1. "How do we know EU data stays in the EU — not just today, but during failover, disaster recovery, and edge caching?" — Will push on every data flow, especially DR replication targets, CDN edge nodes, and any third-party services in the stack.
2. "What is the data transfer mechanism for any APAC-facing services, and is there a current TIA?" — Post-Schrems II awareness. Will block any US-region or APAC infrastructure without documented Transfer Impact Assessment and executed 2021 SCCs.
3. "I want to review the architecture before it is finalized, not after." — Will insist on being a design-phase stakeholder, not just a sign-off. Any process that treats him as a late-stage approver will generate resistance.

### Language They Think In
Risk, controls, audit trail, evidence, jurisdiction, regulatory exposure, accountability, documented decisions. Will respond to specific legal frameworks (GDPR Article 44–46, SCCs, EDPB guidance) and to architecture diagrams that annotate data flows with jurisdictional labels. Abstract "we'll handle compliance" language will lose him immediately.

### Influence / Decision Authority
Veto power on any proposal that cannot satisfy EU data residency requirements. Even if Elena approves, Dr. Patel can halt deployment. He is not the budget owner but is an effective blocker.

---

## Sofia Nguyen — Engineering Lead

### Stated Concern
"We can't take on a migration that doubles our workload." Team of 12, stretched thin.

### Likely Hidden / Underlying Concern
Sofia's concern is partly about the team and partly about **her own credibility as a leader**. Being handed an ambitious architecture that her team cannot deliver makes her look like she failed to advocate for realistic constraints. The deeper fear is not just workload — it is **being set up to fail in front of Elena and the rest of the company**.

She is also likely the most technically accurate person in the room. While Elena and Dr. Patel operate at the strategic and compliance levels, Sofia knows exactly how much technical debt is present, how long each component will actually take to migrate, and which team members have which skill gaps. Her pushback on complexity is grounded in real delivery experience, not resistance to change.

Secondary concern: **knowledge concentration risk**. On a 12-person team managing a custom monolith, 1–2 people likely hold most of the system knowledge. A migration that requires those people to split focus between keeping lights on and building new systems is extremely fragile.

### Top 3 Predicted Objections
1. "My team doesn't have IaC experience — who supports the new infrastructure once it's built?" — Will push on knowledge transfer, documentation, and ongoing support model before committing to any new tooling.
2. "What's the parallel run period? We can't hard-cut." — Will require a phased transition with both systems running simultaneously for a defined period, adding operational overhead during the migration window.
3. "Show me what the team's workload looks like during migration, week by week." — Will want a realistic delivery plan that accounts for BAU maintenance, not just net-new build work.

### Language They Think In
Capacity, delivery risk, runways, rollback plans, operational overhead, knowledge transfer, team morale. Will respond to phased plans with clear milestones, operational runbooks, managed service options that reduce toil, and honest conversation about what the team will and won't be able to do.

### Influence / Decision Authority
Not the final approver, but a critical implementation gatekeeper. A plan that Sofia doesn't believe in will fail during execution even if Elena and Dr. Patel sign off. Her buy-in is required for delivery credibility.

---

## Stakeholder Conflicts

### Conflict 1 — Cost Predictability (Elena) vs. Multi-Region Compliance (Dr. Patel)
**This is the central tension in this engagement.** Dr. Patel's EU data residency requirement, taken seriously, means EU-region primary infrastructure with a warm standby in a second EU region. APAC delivery complicates this further — any APAC infrastructure that touches personal data requires TIAs and SCCs. Multi-region architecture is significantly more expensive than single-region. Elena's cost-predictability mandate directly conflicts with Dr. Patel's minimum compliance footprint. **Resolution path:** Architecturally separate the data plane (EU-resident, GDPR-controlled) from the delivery plane (stateless CDN edge nodes globally, no PII). This is technically feasible but must be explained to both stakeholders in their respective languages — compliance controls language for Patel, cost model with EU-resident baseline for Elena.

### Conflict 2 — Ambitious Modernization (Elena) vs. Delivery Capacity (Sofia)
Elena's mandate to tie modernization to measurable outcomes implies visible, significant changes. Sofia's team is already at capacity managing a legacy system. The conflict is between the scope of change Elena wants to demonstrate and the velocity Sofia's team can realistically deliver without burning out or breaking things. **Resolution path:** Phased delivery with an explicit 90-day Phase 1 focused on operational relief (IaC, observability, monitoring) that produces measurable wins for Elena while reducing toil for Sofia's team — creating capacity for Phase 2 work.

### Conflict 3 — Compliance Rigor (Dr. Patel) vs. Team Capacity (Sofia)
GDPR compliance work — TIAs, SCCs, audit trails, data flow documentation, control testing — is labor-intensive engineering work. On a 12-person team already at capacity, compliance work competes directly with migration work. Dr. Patel will want comprehensive controls; Sofia's team has to implement them. **Resolution path:** Managed AWS services (RDS, S3 with server-side encryption, CloudTrail, Config) reduce the compliance implementation burden vs. self-managed equivalents. Frame to Dr. Patel as "AWS handles the control; you get the audit artifact." Frame to Sofia as "less undifferentiated compliance plumbing for the team to build and maintain."

### Conflict 4 — Decision Authority Ambiguity
`[VERIFY]` It is not clear who owns the final architecture decision — Elena (budget), Dr. Patel (compliance veto), or consensus. If they have conflicting positions and no clear tiebreaker, the engagement can stall at the architecture review stage. **Surface this in the first meeting.** See questions.md.

---

## Summary Risk Matrix

| Stakeholder | Will accelerate if... | Will block if... |
|-------------|----------------------|-----------------|
| Elena | Clear ROI model, cost controls, phased visible wins | No numbers, no cost model, open-ended timeline |
| Dr. Patel | Data flows annotated with jurisdictions from day 1, included in design phase | Compliance treated as late-stage sign-off, any EU data leaving EEA without documented controls |
| Sofia | Phased plan, immediate operational relief, managed services reduce toil | Big-bang migration, no support model post-deployment, IaC training not resourced |
