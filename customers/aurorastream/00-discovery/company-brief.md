# Company Brief: AuroraStream Entertainment
**Prepared:** 2026-05-19  **Meeting:** Week of 2026-05-25  **Duration:** ~3 days

> **Note on company research:** No corporate footprint for "AuroraStream Entertainment" was found in web searches — no press releases, LinkedIn company profile matching the described scale, funding announcements, or regulatory filings. Entities found with similar names (a Facebook family-programming page, an Iceland marketing firm, a free-movie site, an IPTV reseller) do not match the profile. **AuroraStream Entertainment is treated as a private or fictional company for the purposes of this engagement.** All industry findings below are drawn from comparable public companies and are labeled `[INDUSTRY PROXY]`.

---

## Industry & Business Model

AuroraStream operates in the global OTT (over-the-top) streaming and digital content delivery space. Based on the described stack (Java monolith, custom transcoding pipeline, PostgreSQL + Redis, CDN delivery, EU compliance requirements, APAC performance issues), the business model is consistent with a **subscription video-on-demand (SVOD) platform with live event streaming capability** — likely serving EU as its primary regulated market with growth into APAC.

`[INDUSTRY PROXY]` The global video streaming market was valued at approximately $131 billion in 2024 and is forecast to reach ~$600 billion by 2033 (CAGR ~18%). Connected TV surpassed combined broadcast and cable viewing for the first time in May 2025, reaching 44.8% of total TV consumption — a structural shift that increases infrastructure demand across the board.

`[INDUSTRY PROXY]` The FIFA 2026 World Cup is identified as the single largest technology investment driver for streaming infrastructure in 2026. Platforms without hardened live-event scaling and DR strategies are exposed to exactly the kind of latency-spike and outage risk AuroraStream describes as a current pain point.

---

## Company Scale

`[VERIFY]` No public data on subscriber count, content library size, or revenue. These are critical unknowns to surface in the first meeting (see questions.md).

Known from project-context.md:
- Engineering team of 12 (Sofia Nguyen's org)
- On-premises legacy Java monolith
- Custom-built transcoding pipeline (not AWS Elemental or commercial equivalent)
- CDN with documented APAC performance issues
- No DR strategy in place
- No IaC (manual CI/CD)

`[ASSUMPTION: Mid-market platform — too large for pure SaaS tooling but too small for Netflix-scale custom engineering. Team size of 12 and a custom-but-manual stack is consistent with a platform serving hundreds of thousands to low millions of concurrent streams.]`

---

## Recent News & Strategic Context

No AuroraStream-specific news found. The following industry signals are directly relevant to AuroraStream's described situation:

`[INDUSTRY PROXY]` After several high-profile streaming outages in 2024–2025, disaster recovery has moved from an afterthought to a **board-level priority** across the industry. AuroraStream has no DR strategy — this is a risk that their board is likely already aware of as an industry trend, even if it hasn't been formally raised internally.

`[INDUSTRY PROXY]` ~20% subscriber churn was recorded across OTT platforms in 2024 due to overlapping content catalogs and rising subscription costs. For AuroraStream, cost overruns that drive price increases, combined with CDN performance issues in APAC, create a compounding churn risk.

`[INDUSTRY PROXY]` EDPB (European Data Protection Board) 2026 enforcement focus is specifically targeting **inadequate third-country transfer disclosures** — generic privacy notice language is no longer sufficient. This is a live regulatory risk for any streaming platform with non-EU infrastructure components. Directly relevant to Dr. Patel's concerns.

---

## Top 5 Industry Challenges

### 1. Cloud cost unpredictability at peak scale
`[INDUSTRY PROXY]` Live events (sports, concerts, series premieres) create extreme traffic spikes that are difficult to pre-provision. Platforms consistently report cloud bills that spike 5–10x during major events. Without reserved capacity strategies or intelligent autoscaling, a single event can blow a quarterly budget. **Elena Markovic's "runaway cloud bill" concern is an industry-wide pattern, not an AuroraStream-specific anomaly.**

### 2. Multi-region compliance complexity (EU data residency + APAC delivery)
`[INDUSTRY PROXY]` GDPR does not mandate EU data hosting, but restricts data transfer outside the EEA without adequate safeguards. Post-Schrems II, US-based infrastructure requires Transfer Impact Assessments (TIAs) and current Standard Contractual Clauses (2021 EC form). Platforms serving both EU users and APAC users must architect for **data residency in the EU while still achieving low-latency delivery in APAC** — these two goals are in fundamental tension at the infrastructure level.

### 3. Legacy transcoding pipeline modernization
`[INDUSTRY PROXY]` Custom-built transcoding pipelines are a common legacy liability. The AWS Elemental stack (MediaLive for live encoding → MediaPackage for adaptive bitrate packaging → CloudFront for delivery; MediaConvert for VOD) has become the industry reference pattern. Custom pipelines built pre-cloud struggle with H.265/HEVC and AV1 support, ABR ladder optimization, and QVBR (Quality-Defined Variable Bitrate), which can reduce bandwidth costs by ~30% vs. constant bitrate.

### 4. APAC last-mile latency and CDN coverage
`[INDUSTRY PROXY]` APAC is structurally challenging: significant variation between urban high-speed infrastructure and remote areas with inconsistent last-mile connectivity. Peak-hour CDN performance degrades when ingest servers are overwhelmed. Platforms without APAC-native edge nodes or Origin Shield configurations experience visible quality degradation during evening peak hours and live events — exactly matching AuroraStream's described pain.

### 5. Operational complexity with small teams
`[INDUSTRY PROXY]` The combination of fragmented logging/monitoring, manual CI/CD, no IaC, and no DR — all present at AuroraStream — represents a tech debt compounding problem. A 12-person team managing this manually is operating at or above sustainable cognitive capacity. Any modernization project that doesn't reduce operational complexity first will fail due to team burnout before architectural gains materialize.

---

## Common Architecture Patterns in This Space

`[INDUSTRY PROXY]` The following patterns are well-documented for platforms at AuroraStream's likely scale:

**VOD Delivery:**
- Ingest to S3 → AWS Elemental MediaConvert (transcoding) → S3 outputs → CloudFront distribution with origin shield

**Live Streaming:**
- Contribution feed → AWS Elemental MediaLive (encode, redundant AZs) → MediaPackage (ABR packaging: HLS, DASH, CMAF) → CloudFront (global delivery)

**Data / Control Plane:**
- EU-resident data: RDS/Aurora PostgreSQL in eu-west-1 or eu-central-1
- APAC delivery: CloudFront edge cache + regional cache nodes, no customer PII leaving EU
- Observability: CloudWatch + managed Grafana/OpenSearch for centralized logging (addresses "fragmented logging" pain)

**DR:**
- Warm standby cross-region (EU primary → EU secondary region), RPO/RTO aligned to SLA

`[VERIFY]` Architecture pattern selection will depend on scale (concurrent streams, library size) and budget — do not pre-propose until meeting.

---

## Compliance & Regulatory Requirements

**GDPR (confirmed requirement):**
- Restricts transfer of EU personal data outside EEA without safeguards
- Does not mandate EU hosting per se, but EU hosting is the lowest-friction compliance path
- 2026 EDPB enforcement focus: explicit third-country transfer disclosures in privacy notices required (generic language insufficient)
- Post-Schrems II: US-infrastructure components require TIAs + current 2021 SCCs

**Content Licensing:**
`[VERIFY]` Content licensing agreements typically include geo-restriction requirements — AuroraStream must enforce geographic content availability windows. CDN geo-blocking and token authentication are standard technical controls.

**Additional compliance to verify:**
- `[VERIFY]` PCI DSS — if payment processing is in-scope (subscription billing)
- `[VERIFY]` SOC 2 Type II — increasingly required by enterprise B2B partners
- `[VERIFY]` Any national-level regulations in specific APAC markets (Australia, Japan, South Korea have specific data handling requirements)
- `[VERIFY]` NIS2 Directive (EU) — effective October 2024, applies to "essential and important entities" including digital infrastructure; streaming platforms above threshold size may be in scope

---

## Competitive Landscape

`[INDUSTRY PROXY]` The OTT market is highly consolidated at the top (Netflix ~325M subscribers, Disney+, Max, Paramount+, Peacock, Apple TV+) but the mid-market and regional segments remain contested. Competitive pressures relevant to AuroraStream:

- **Price pressure:** After multiple price increases in 2024–2025, subscriber churn is rate-sensitive. Cost overruns that force price hikes directly impact competitive position.
- **Content costs:** Content acquisition/licensing is the primary cost driver for OTT platforms. Infrastructure costs are secondary but highly visible during events.
- **User experience:** Buffering, startup latency, and quality degradation during live events are leading churn drivers. APAC CDN issues are a direct competitive liability.
- **Ad-supported tiers:** `[VERIFY]` Whether AuroraStream has an ad-supported (AVOD) tier affects infrastructure design (ad insertion, targeting, CSAI vs SSAI).

---

## Stakeholder-Specific Signals

### Elena Markovic (CTO) — Cost Predictability
The "runaway cloud bill" concern is not paranoia — it is an industry-wide documented pattern. The FIFA 2026 World Cup cycle is creating exactly the kind of live-event traffic spikes that blow budgets on platforms without reserved capacity or spending caps. Elena's request to tie modernization to **measurable business outcomes** aligns with industry best practice: cost-per-stream, CDN cost-per-GB, and encoding cost reduction (30% via QVBR) are the metrics that make ROI tangible. The right framing for Elena is not "cloud migration" — it is **"cost predictability and unit economics improvement."**

### Dr. Ravi Patel (CISO) — EU Data Residency
The previous failed migration that "mishandled data residency" is especially high-stakes in 2026: EDPB is actively escalating enforcement specifically on third-country transfer disclosures. Dr. Patel's position is well-founded in current regulatory reality. The central tension he faces is that APAC delivery performance improvements will likely require infrastructure outside the EU — these two requirements (EU data residency + APAC low latency) need to be architecturally separated (EU resident data plane vs. stateless APAC CDN edge). Any proposal must make this separation explicit and auditable. Standard Contractual Clauses alone are not sufficient without accompanying TIA documentation.

### Sofia Nguyen (Engineering Lead) — Team Capacity
A 12-person team currently managing a legacy monolith, custom transcoding, manual CI/CD, no IaC, and no DR is already at or near its sustainable operational capacity. Industry signal confirms that adding compliance work (GDPR audit trails, TIAs) on top of migration work on top of BAU is the most common reason mid-market platform modernizations stall. The right framing for Sofia is **phased delivery with immediate operational relief** — specifically, IaC and observability improvements that reduce toil in the first 90 days before adding new capabilities.

---

## Sources

- [Roundup: Streaming Industry Predictions for 2026 — Streaming Media](https://www.streamingmedia.com/Articles/News/Online-Video-News/Roundup-Streaming-Industry-Predictions-for-2026-172903.aspx)
- [Top 4 Streaming Infrastructure Trends to Watch in 2026 — Servers.com](https://www.servers.com/blog/streaming-infrastructure-trends)
- [Streaming's Next Phase Demands a New Kind of Infrastructure — Streaming Media Global](https://www.streamingmediaglobal.com/Articles/Post/Blog/Streamings-Next-Phase-Demands-a-New-Kind-of-Infrastructure-174346.aspx)
- [Architecture overview — Live Streaming on AWS (AWS Docs)](https://docs.aws.amazon.com/solutions/latest/live-streaming-on-aws/architecture-overview.html)
- [Build a resilient cross-region live streaming architecture on AWS — AWS Blog](https://aws.amazon.com/blogs/media/build-a-resilient-cross-region-live-streaming-architecture-on-aws/)
- [AWS Video Streaming: Complete Architecture Guide — OrangeLoops](https://orangeloops.com/2025/10/building-a-scalable-video-streaming-solution-with-aws-a-complete-guide/)
- [GDPR Data Residency Requirements — GDPR Local](https://gdprlocal.com/gdpr-data-residency-requirements/)
- [EU Data Sovereignty Requirements — Kiteworks](https://www.kiteworks.com/gdpr-compliance/eu-data-sovereignty-gdpr-compliance/)
- [European Digital Compliance (November 2025) — Morrison Foerster](https://www.mofo.com/resources/insights/251103-european-digital-compliance-key-digital-regulation)
- [Inside Netflix's AWS Strategy: Cost Efficiency At Scale — CloudZero](https://www.cloudzero.com/blog/netflix-aws/)
- [OTT Streaming Market Forecast 2026–2035 — National Law Review](https://natlawreview.com/press-releases/ott-streaming-market-forecast-2026-2035-content-consumption-trends-and)
- [CDN for Live Streaming in 2025 — VideoSDK](https://videosdk.live/developer-hub/media-server/cdn-for-live-streaming)
- [Why sub-second latency is no longer optional for APAC's Live Game Studios — ASGAM](https://asgam.com/2025/11/06/why-sub-second-latency-is-no-longer-optional-for-apacs-live-game-studios/)
