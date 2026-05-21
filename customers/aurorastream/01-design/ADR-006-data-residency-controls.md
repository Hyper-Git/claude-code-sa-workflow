# ADR-006: EU Data Residency Technical Controls
**Date:** 2026-05-19
**Status:** Proposed
**Deciders:** SA + Dr. Ravi Patel (CISO)

## Context
Dr. Ravi Patel's non-negotiable requirement is that no EU customer personal data leaves the EEA without explicit controls. This requirement is reinforced by a previous cloud migration that mishandled data residency, eroding internal trust. In 2026, EDPB enforcement is specifically targeting inadequate third-country transfer disclosures; AuroraStream cannot rely on generic privacy notice language. The architecture must implement technical controls — not just policy commitments — that make EU data residency enforceable, auditable, and documentable to a regulator.

## Decision
We will implement EU data residency through four layered technical controls: (1) all stateful data services deployed exclusively in AWS EU regions (eu-west-1 primary, eu-central-1 DR — both within EEA); (2) AWS KMS Customer Managed Keys with single-region scope in eu-west-1, rendering EU-encrypted data cryptographically undecryptable outside the EEA; (3) Aurora Global Database replication target restricted to eu-central-1 (Frankfurt), with replication to non-EU regions blocked by IAM policy; and (4) CloudFront delivery plane restricted to serving stateless encoded video segments with no PII in transit to edge nodes.

## Rationale
Ravi's requirement has three components that each need a distinct control: data must not *leave* the EU (addressed by region selection and IAM replication restrictions); data must not be *readable* outside the EU even if accidentally replicated (addressed by KMS single-region keys — a key scoped to eu-west-1 cannot be used by any service in a non-EU region); and the *delivery plane* that reaches APAC users must be architecturally incapable of carrying PII (addressed by the CloudFront stateless segment delivery model in ADR-005). Together these controls form a defence-in-depth posture that Ravi can document to a GDPR supervisory authority with specific technical evidence, not just vendor compliance certifications. The prior incident that "mishandled data residency" is likely attributable to controls that were policy-level but not enforced technically — this architecture makes violation technically infeasible at the infrastructure layer, not just contractually prohibited.

## Alternatives Considered

### AWS Data Residency Contractual Controls Only (DPA + SCCs)
- **Why rejected:** Ravi was burned by a migration that relied on vendor commitments without technical enforcement. Post-Schrems II, contractual mechanisms (SCCs, DPAs) are necessary but not sufficient — a Transfer Impact Assessment is required, and technical supplementary measures are expected by EDPB guidance. A purely contractual approach leaves the architecture dependent on AWS's compliance posture rather than AuroraStream's own technical controls. Ravi will not accept this.

### AWS European Sovereign Cloud
- **Why rejected:** The AWS European Sovereign Cloud (available January 2026) provides the highest isolation — EU-resident operations staff, no access from outside the EU. However, it is not yet generally available for all services and carries significant premium pricing. It is the correct choice for workloads with the most stringent regulatory requirements (e.g. health data, financial services under NIS2 critical infrastructure classification). AuroraStream's current GDPR requirements are met by standard EU region deployment with KMS single-region keys — if regulatory requirements escalate (e.g. NIS2 scope confirmation), this option should be revisited.

### Multi-Region Active-Active (EU + APAC data planes)
- **Why rejected:** An active-active architecture with an APAC data plane would require replicating user data to APAC regions, triggering GDPR third-country transfer requirements and requiring a Transfer Impact Assessment (TIA) plus 2021 Standard Contractual Clauses for each non-EEA region. The engineering effort to implement compliant TIAs and the operational complexity of managing cross-region data consistency are incompatible with Sofia's team capacity. The APAC latency requirement is addressed at the delivery layer (CloudFront Origin Shield) without requiring an APAC data plane.

## Consequences

### Positive
- KMS single-region keys provide a cryptographic, non-bypassable data residency control that survives accidental misconfiguration
- IAM policies blocking Aurora replication to non-EU regions are auditable via CloudTrail and detectable via AWS Config rules
- CloudTrail organisation-wide logging provides Ravi with a complete audit trail of all API calls to data-plane services, satisfying EDPB requirements for documented controls
- Architecture is documentable to GDPR supervisory authorities with specific technical evidence

### Negative / Trade-offs
- KMS single-region keys cannot be used for cross-region operations — if future use cases require data to legitimately flow outside the EU (e.g. APAC user-generated content upload), a separate key policy design is required
- The compliance boundary is only as strong as the data classification — if PII flows into services not covered by these controls (e.g. third-party analytics, CDN access logs containing IP addresses), the residency boundary is incomplete

### Risks
- [RISK: Data classification inventory not complete — CDN access logs, analytics pipelines, and third-party integrations may carry PII outside the controlled boundary without explicit design. Mitigation: complete data classification inventory (gap-analysis.md BLOCKER BG2) before Phase 2 cutover. Include Ravi in data flow review.]
- [RISK: NIS2 Directive scope — AuroraStream may qualify as an "important entity" under NIS2 (effective October 2024) depending on size and revenue. If in scope, additional security controls and incident reporting requirements apply. Mitigation: confirm NIS2 applicability with Ravi in follow-up call.]
- [RISK: Third-party service integrations — billing and analytics system dependencies are unknown (gap-analysis.md IMPORTANT-3). If these systems are hosted outside the EU, PII flowing to them triggers transfer restrictions. Mitigation: audit third-party integrations for data flows before Phase 3.]

## Review Triggers
- When data classification inventory is complete — controls may need to be extended to additional services
- If NIS2 applicability is confirmed — AWS European Sovereign Cloud or additional controls may be required
- If AuroraStream expands to serve users in countries with national data localisation requirements (Russia, China, India) — country-specific data residency controls are required beyond GDPR
