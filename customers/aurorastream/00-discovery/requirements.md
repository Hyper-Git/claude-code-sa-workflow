# Requirements: AuroraStream Entertainment

**Source:** Discovery meeting 2026-05-25

---

## Functional Requirements

1. **Content delivery with improved APAC performance** — latency reduction during live streaming events in the APAC region is an explicit CTO mandate. Solution must address CDN strategy or edge delivery for this geography. (Source: Elena, reinforced by "APAC users complain the most.")
2. **Content management system modernisation** — the legacy CMS is described as blocking development velocity. Replacement or modernisation is a stated driver, but migration sequencing and dependencies are not yet defined.
3. **Cost visibility and controls for live-event traffic** — not just cost reduction (25% target), but predictability of the cloud bill. Requires spend guardrails, alerting, and ideally auto-scaling with a ceiling. (Source: Elena — "the board hates surprises.")
4. **Disaster recovery capability** — no DR strategy exists today. Both the CISO and Engineering Lead flagged this as a gap. RTO/RPO targets have not yet been defined. [BLOCKER: must resolve before architecture can be designed — see Open Questions.]
5. **Deployment pipeline with reduced release risk** — Sofia described every release as "a gamble." CI/CD modernisation and IaC are implied requirements to reduce deployment risk.

---

## Non-Functional Requirements

1. **EU data residency** — customer data must remain within EU regions unless explicit controls are implemented. This is a hard, non-negotiable requirement from the CISO. Prior incident with another provider makes this politically loaded, not only technical. GDPR compliance assumed as baseline.
2. **Audit visibility and transparency** — Ravi explicitly rejected "black-box services." All services used must support audit logging and access visibility. This has implications for managed service selection (e.g., fully managed but opaque services may be rejected).
3. **Operational simplicity for a 12-person team** — Sofia's team has ~30% capacity for modernisation. Any architecture must be operable with that constraint. Complex multi-region active-active setups are unlikely to be acceptable given the team's current workload.
4. **Cost reduction of at least 25%** — Elena stated this as a minimum target. [ASSUMPTION: This is measured against current total infrastructure spend, which has not been disclosed. Baseline cost data is needed to validate.]
5. **Encryption at rest and in transit** — implied by GDPR and confirmed by Ravi's audit/residency requirements. Standard expectation.
6. **Consistent access controls** — Ravi flagged "lack of consistent access controls" as a current pain point. IAM, role-based access, and service-level access policies are required.
7. **Scalability for live streaming events** — peak load behaviour (concurrent streams, spike traffic) must be handled without the unpredictable cost spikes that currently occur. [VERIFY: Scale numbers — peak concurrent streams, APAC user share, content library size — not yet provided. See Open Questions.]

---

## Constraints

1. **Budget:** Constrained until Q4 (Elena: "Budget is tight until Q4"). [ASSUMPTION: Q4 2026, calendar year, i.e., October–December. This is a timeline signal — architecture must be decision-ready to capture Q4 budget. Verify whether this refers to calendar or fiscal Q4.]
2. **EU data residency — hard limit** (Ravi): No customer data leaves EU without explicit, auditable controls. Non-negotiable.
3. **Team capacity:** Only ~30% of 12 engineers available for modernisation. Migration design must be scoped to this limit. No big-bang migrations. (Source: Sofia.)
4. **Migration risk tolerance:** Low. The monolith is brittle and any change risks unexpected failures. Phased, low-disruption migration approach required. (Source: Sofia.)
5. **No IaC today:** Starting from zero for infrastructure-as-code. Training and tool selection must be factored into timeline. (Source: Sofia — "manual deployments, no IaC.")
6. **No formal DR:** Any DR capability is net-new investment, not an extension of existing capability.

---

## Open Questions

The following must be resolved before architecture can proceed. See also `gap-analysis.md` for priority classification.

1. **RTO/RPO targets** — what are the acceptable recovery time and recovery point objectives for (a) the streaming platform and (b) the CMS? [BLOCKER — no DR architecture can be designed without this.]
2. **Scale figures** — peak concurrent streams, total APAC user share, content library size. [BLOCKER — cannot size infrastructure or validate APAC latency strategy without this.]
3. **Current infrastructure cost baseline** — needed to validate the 25% reduction target. What does the current monthly spend look like, and how much of that is live-event related? [BLOCKER for ROI modelling.]
4. **Data migration sequencing and dependencies** — what must migrate before what? Are billing and analytics tightly coupled to the monolith? (SA raised in meeting; Elena agreed to provide.)
5. **Integration dependencies with billing and analytics** — are these internal systems, third-party SaaS, or both? Any APIs currently tied to the monolith? (SA raised in meeting.)
6. **Preferred cloud provider or existing contracts** — no cloud provider preference was stated. Any existing commitments or Enterprise Discount Programme agreements? [IMPORTANT for solution design.]
7. **Compliance certifications beyond GDPR** — PCI DSS (if payment data flows through the platform), SOC 2, ISO 27001? [VERIFY with Ravi in follow-up.]
8. **Q4 budget clarification** — calendar year or fiscal year? Is the implication that architecture must be deployable, or only decided, by Q4?
9. **Decision authority** — the meeting revealed that Elena (cost/outcomes), Ravi (security/compliance veto), and Sofia (workload veto) each hold a hard line. Who breaks a tie? Who has final sign-off?
