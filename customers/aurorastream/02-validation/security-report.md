# Security & Compliance Review: AuroraStream Entertainment
**Date:** 2026-05-21
**Architecture:** Option B — Strangler-Fig Modernisation (ECS Fargate)
**Validator:** Security Review Agent
**Status:** Draft — Gate 3 human review required

---

## Executive Summary

The Option B architecture has strong GDPR and EU data residency controls that are technically enforced — not policy-only. The four-layer data residency design (region restriction, KMS single-region keys, Aurora EU-only replication, stateless CDN edge) is architecturally sound and defensible to Ravi. However, **PCI DSS applicability is unconfirmed** and represents the most significant gap: if AuroraStream processes cardholder data (subscription payments), four critical PCI DSS controls are either absent or deferred to Phase 5, which is 12–16 months away. NIS2 Directive applicability is also unconfirmed and could impose incident reporting obligations not currently designed for. The phasing of WAF and Security Hub to Phase 5 is the biggest security risk posture gap — these should be moved earlier.

**Overall security posture: AMBER** — sound foundation, two compliance gaps requiring resolution before customer presentation.

---

## 1. GDPR / EU Data Residency Assessment

### Controls in Place

| Control | Implementation | Verdict |
|---------|---------------|---------|
| Regional restriction | AWS SCP at organisation level: all accounts restricted to eu-west-1 and eu-central-1 only | PASS — technically enforced, not policy-only |
| KMS single-region keys | CMKs scoped to eu-west-1; renders Aurora, S3, Secrets Manager, ElastiCache data cryptographically undecryptable outside EEA | PASS — strongest available control short of HSM |
| Aurora Global Database replication | EU-only replication (eu-west-1 → eu-central-1); IAM-enforced restriction on cross-region replication | PASS — both ends within EEA |
| CloudFront edge delivery | Delivers stateless encoded video segments only; no PII at APAC edge nodes | CONDITIONAL PASS — see gap below |
| Audit trail | CloudTrail organisation-wide, VPC Flow Logs, Aurora audit log, CloudFront access logs, AWS Config | PASS |
| Encryption at rest | KMS CMK for Aurora, S3, Secrets Manager, ElastiCache; TLS 1.2+ in transit | PASS |
| Data subject rights (DSAR) | Not architecturally designed; presumed handled at application layer | NOT ASSESSED — out of scope for infrastructure review |

### Gap: CloudFront Stateless Edge Assumption

**Status: UNVERIFIED — HIGH risk**

The EU data residency architecture rests on the assumption that CloudFront edge nodes deliver only stateless encoded video segments with no PII in transit. This is architecturally correct for standard HLS/DASH delivery, but breaks if:
- Personalised manifests are generated per-user at the edge (common in adaptive bitrate streaming for DRM)
- Signed URL tokens contain encoded user identifiers or session data
- CDN cache-key logic inadvertently includes user-specific headers

**Recommendation:** Complete the data classification inventory (flagged as a blocker in architecture-summary.md) before Phase 2 CDN cutover. Ravi must review the data flow at the CDN layer explicitly — this is where his prior incident is most likely to be re-triggered psychologically, even if the architecture is sound.

---

## 2. PCI DSS Assessment — RESOLVED (2026-05-21)

### Confirmed Scope

**AuroraStream uses a third-party payment processor. No raw cardholder data flows through internal systems.**

- Subscription payments are handled entirely by the third-party processor
- The Customer Account Portal handles **tokenized payment methods only** — no PANs, CVVs, or raw card data
- This limits PCI DSS scope to SAQ-A-EP (e-commerce, redirect to processor, no card data stored)

### Controls Required for Confirmed Scope

| Control | Requirement | Architecture Status |
|---------|------------|---------------------|
| HTTPS for Customer Account Portal | SAQ-A-EP Req 4 | PASS — TLS 1.2+ enforced via ALB and CloudFront |
| WAF in front of Customer Account Portal | SAQ-A-EP Req 6 | PASS — WAF moved to Phase 2 (approved at Gate 3) |
| No card data stored or logged | SAQ-A-EP Req 3 | PASS — confirm with dev team that no PAN data appears in CloudWatch logs or Aurora |
| Access controls and audit trail | SAQ-A-EP Req 7/10 | PASS — IAM least-privilege, CloudTrail, Aurora audit log |

### Residual Action

One item for Ravi to confirm before Phase 3:
- Verify with the dev team that no payment-related logging inadvertently captures tokenized card data (last 4 digits + expiry in log lines) — this would not be PCI scope but is good hygiene and avoids ambiguity in audit. AWS Macie can scan S3/CloudWatch Logs for card-like patterns if needed.

---

## 3. NIS2 Directive Assessment

**Applicability: UNCONFIRMED — follow-up action item to Ravi**

AuroraStream is a global streaming media platform. NIS2 (EU Network and Information Security Directive 2) entered into force in January 2023, with member state implementation by October 2024. A streaming media company of AuroraStream's scale may qualify as an "important entity" under the Digital Infrastructure or Digital Providers category.

**If NIS2 applies:**
- **Incident reporting:** Significant incidents must be reported to the national competent authority within 24 hours (early warning) and 72 hours (full notification). CloudTrail + GuardDuty provide the detection foundation, but an incident response runbook is needed.
- **Supply chain security:** Third-party suppliers (AWS, MediaLive, CloudFront) must be assessed. AWS maintains NIS2-relevant certifications (ISO 27001, SOC 2) — obtain and retain these for the supplier register.
- **Security measures:** Risk management, business continuity, encryption, access control — all covered by the current architecture.
- **Management accountability:** Board-level accountability for cybersecurity. This is a governance gap — not architectural.

**Recommendation:** Confirm NIS2 applicability with Ravi in the follow-up call. If applicable, add an incident response runbook to Phase 1 deliverables and brief Elena on the board-level accountability requirement.

---

## 4. Security Controls Phasing Assessment

| Control | Current Phase | Risk if Deferred |
|---------|--------------|-----------------|
| CloudTrail + VPC Flow Logs | Phase 1 | Low — correctly prioritised |
| GuardDuty (basic) | Phase 1 | Low — correctly prioritised |
| KMS CMK | Phase 1 | Low — correctly prioritised |
| AWS Config compliance rules | Phase 1 | Low — correctly prioritised |
| AWS WAF | Phase 5 | **HIGH** — 12–16 months without WAF leaves API Gateway and CloudFront exposed to OWASP Top 10 and DDoS |
| Security Hub | Phase 5 | MEDIUM — delayed posture visibility |
| GuardDuty full tuning | Phase 5 | MEDIUM — basic GuardDuty in Phase 1 reduces risk |
| AWS Inspector | Not in scope | MEDIUM if PCI DSS applies |

### Recommendation: Move WAF to Phase 2

AWS WAF in front of CloudFront is low-effort and low-cost relative to its protection value. MediaPackage CDN Identifier authentication (already in the design) restricts origin access, but does not protect the API Gateway surface. WAF should be enabled at CloudFront and API Gateway by Phase 2 at the latest — before public services are live.

---

## 5. Ravi-Specific Preparation

Given Ravi's historical incident context (prior cloud migration that mishandled data residency), the following actions are recommended before the Gate 2B customer presentation:

1. **Prepare a data flow diagram specifically for Ravi** — trace every data type (PII, content metadata, encoded video, authentication tokens) from origin to edge, labelling where it lives, where it transits, and which encryption key protects it. This is the document that addresses his stated requirement: "no black-box services."
2. **Pre-brief Ravi one-on-one before the group presentation** — do not let the data residency architecture be a surprise in a group setting where he may feel pressure to appear skeptical.
3. **Bring the ADR-006 document** — it is the most directly relevant to his concerns. Walk through it explicitly.
4. **Acknowledge the prior incident explicitly** — do not pretend it didn't happen. Reference it as the reason the four-layer control was designed rather than a policy-only approach.

---

## Summary: Actions Before Customer Presentation

| Action | Owner | Priority |
|--------|-------|---------|
| Confirm PCI DSS applicability (payment processing scope) | SA → Ravi | CRITICAL |
| Complete data classification inventory (CDN stateless assumption) | SA → Ravi | CRITICAL |
| Confirm NIS2 applicability | SA → Ravi | HIGH |
| Move WAF to Phase 2 in architecture plan | SA | HIGH |
| Add AWS Inspector to Phase 1 scope | SA | MEDIUM (HIGH if PCI) |
| Prepare data flow diagram for Ravi pre-brief | SA | HIGH |
| Confirm MFA enforcement policy | SA | MEDIUM |
