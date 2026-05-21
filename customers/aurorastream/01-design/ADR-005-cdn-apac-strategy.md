# ADR-005: CDN and APAC Delivery Strategy — CloudFront with Origin Shield
**Date:** 2026-05-19
**Status:** Proposed
**Deciders:** SA + Elena Markovic (CTO), Dr. Ravi Patel (CISO)

## Context
AuroraStream has documented CDN performance issues in APAC — the specific root cause (CDN coverage, Origin Shield absence, last-mile, or origin stack latency) is unconfirmed but APAC latency during live events is Elena's top performance priority. The current CDN configuration is unknown. Ravi's EU data residency requirement creates an architectural tension: improving APAC delivery performance typically requires infrastructure closer to APAC users, but no EU customer PII can leave the EEA. These two requirements must be architecturally separated.

## Decision
We will use Amazon CloudFront as the primary CDN with Origin Shield enabled in ap-southeast-1 (Singapore) as the APAC regional cache, serving only stateless encoded video segments (no PII). All stateful data (user records, subscription metadata, PII) remains exclusively in AWS EU regions and never flows to CloudFront edge nodes or Origin Shield.

## Rationale
The EU data residency and APAC performance requirements are reconcilable only if the delivery plane (stateless video segments, manifests) is architecturally separated from the data plane (user PII, content metadata). CloudFront achieves this separation naturally: edge nodes cache and serve encoded video from S3 (eu-west-1 origin), but no user personal data is stored at or transmitted through edge locations. Origin Shield in ap-southeast-1 collapses multiple APAC edge requests into single origin fetches, reducing origin load and improving cache hit ratios — AWS reports p90 first-byte latency reductions of 56–67% for cross-region fetches with Origin Shield enabled. This directly addresses Elena's APAC performance mandate without a single byte of EU customer PII leaving the EEA, satisfying Ravi's hard requirement. CloudFront signed URLs enforce content authorisation at the edge without requiring APAC infrastructure to validate against EU-resident auth systems.

## Alternatives Considered

### Multi-CDN (CloudFront + Akamai/Fastly for APAC)
- **Why rejected:** Multi-CDN operations require cache invalidation coordination across providers, health-check failover logic, and origin routing configuration that adds significant operational complexity. Sofia's team at 30% capacity managing a live migration cannot absorb multi-CDN operations without dedicated expertise. CloudFront Origin Shield provides sufficient APAC latency improvement for the current scale without the multi-CDN operational overhead. Multi-CDN is reserved for Option C if AuroraStream reaches a scale where single-CDN is a bottleneck.

### APAC-Regional Origin (S3 bucket in ap-southeast-1)
- **Why rejected:** Replicating content from S3 in eu-west-1 to an S3 bucket in ap-southeast-1 would improve APAC origin fetch performance but introduces a question Ravi cannot currently answer: does the content being replicated carry any user PII (e.g. personalised manifests, user-specific token data)? Until a data classification inventory is complete (flagged as BLOCKER in gap-analysis.md), any replication to non-EU regions risks a GDPR transfer violation. Stateless segment replication via CloudFront's cache — without explicitly copying data to a non-EU bucket — is the safer architectural choice until the data classification is done.

### Existing CDN (retain current provider)
- **Why rejected:** The existing CDN configuration is producing documented APAC performance failures. Its architecture, origin configuration, and data flow are unknown. Retaining it forecloses the Origin Shield optimisation and the CloudFront integration with MediaPackage and signed URL auth that the rest of the architecture depends on.

## Consequences

### Positive
- EU data residency satisfied: CloudFront edges serve only stateless video bytes; no PII in transit to APAC
- Origin Shield in ap-southeast-1 collapses APAC origin fetches, expected 56–67% p90 latency improvement
- CloudFront integrates natively with MediaPackage (HLS/DASH manifests), MediaConvert outputs (S3), and WAF
- Signed URLs provide content authorisation and geo-restriction enforcement at the edge without EU-origin round-trip
- AWS Shield Standard included; WAF can be added for application-layer protection at the CloudFront distribution

### Negative / Trade-offs
- CloudFront is the primary delivery layer — a CloudFront-wide outage (extremely rare) affects all delivery simultaneously; Origin Shield does not provide CDN-level redundancy
- APAC cache hit ratio depends on content popularity — long-tail content with low repeat-request rates may still incur high origin fetch latency; Origin Shield helps but does not eliminate this for niche content
- [ASSUMPTION: ap-southeast-1 (Singapore) is the correct Origin Shield location for AuroraStream's APAC traffic concentration — verify APAC traffic geography in follow-up. If Japan/Korea traffic dominates, ap-northeast-1 (Tokyo) may be preferable.]

### Risks
- [RISK: Data classification not complete — if personalised manifests or signed URL tokens contain PII, the "stateless edge" assumption breaks. Mitigation: complete the data classification inventory (BLOCKER from gap-analysis.md BG2) before Phase 2 CloudFront cutover.]
- [RISK: Geo-restriction enforcement gap — if content licensing requires geographic blocking, CloudFront geo-restriction must be configured before the CDN cutover. Mitigation: audit content licence terms for geo-restriction requirements in Phase 1.]

## Review Triggers
- When data classification inventory is complete — if any PII flows to CDN edge, architecture must be revised
- When APAC traffic geography is confirmed — Origin Shield location may need to change
- If AuroraStream expands into markets with specific CDN performance requirements (China, India), evaluate region-specific CDN partners
