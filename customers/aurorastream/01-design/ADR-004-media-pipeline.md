# ADR-004: Media Pipeline — AWS Elemental Managed Services
**Date:** 2026-05-19
**Status:** Proposed
**Deciders:** SA + Sofia Nguyen (Engineering Lead), Elena Markovic (CTO)

## Context
AuroraStream operates a custom-built transcoding pipeline that handles both VOD and live event encoding. This pipeline was built before managed cloud media services reached maturity. It is tightly coupled to the on-premises stack, requires specialised maintenance knowledge held by a small number of engineers on Sofia's team, and generates unpredictable costs during live events — a direct driver of Elena's "runaway cloud bill" concern. Replacing it is identified as the highest-value, lowest-coupling component to extract in Phase 2 of the strangler-fig migration.

## Decision
We will replace the custom transcoding pipeline with AWS Elemental MediaConvert (VOD transcoding), MediaLive (live event encoding, dual-pipeline for redundancy), and MediaPackage (adaptive bitrate packaging for HLS/DASH/CMAF delivery).

## Rationale
The custom pipeline is the component most responsible for Elena's cost unpredictability: live event spikes are the primary driver of cost overruns, and MediaLive's input-hours billing model makes event costs predictable and pre-estimable. QVBR (Quality-Defined Variable Bitrate) encoding in MediaConvert reduces CDN egress bandwidth by up to 30% vs. constant bitrate — a direct contribution to the 25% cost reduction target. MediaLive's dual-pipeline configuration provides live-event redundancy that the custom pipeline currently lacks, addressing the latency and outage risk AuroraStream experiences during live events. Ravi's "no black-box services" requirement is satisfied: MediaLive and MediaConvert both emit CloudTrail API events, CloudWatch metrics, and detailed job logs. The AWS Live Streaming on AWS solution (Solutions Library) provides a reference CloudFormation/CDK template that reduces the initial setup burden on Sofia's team — they do not need to build the pipeline configuration from scratch.

## Alternatives Considered

### Retain and Migrate Custom Pipeline to EC2/Containers
- **Why rejected:** The custom pipeline is the component most likely to be a single point of knowledge concentration on Sofia's 12-person team. Containerising it preserves the maintenance burden, the codec limitation risks (H.265/AV1 support), and the manual scaling behaviour that causes live-event cost spikes. It delays the QVBR bandwidth savings Elena needs. The engineering effort to containerise and maintain the custom pipeline is comparable to the effort to cut over to MediaConvert — with none of the operational upside.

### Open-Source Transcoding (FFmpeg-based, self-managed on EC2/Fargate)
- **Why rejected:** Self-managed FFmpeg at production scale requires dedicated media engineering expertise — codec tuning, ABR ladder optimisation, packaging format support — that Sofia's team does not have. The operational overhead would increase, not decrease, the team's maintenance burden. Cost predictability does not improve: self-managed compute still spikes during live events without sophisticated autoscaling logic. This option would require a hire Elena's budget does not accommodate.

### Third-Party Transcoding SaaS (Bitmovin, Encoding.com, etc.)
- **Why rejected:** Third-party SaaS introduces a vendor outside the AWS EU-resident architecture, creating potential GDPR data transfer complications for content that carries user metadata. Integration complexity increases. Cost per minute of content is typically higher than MediaConvert at AuroraStream's estimated volume. Ravi's audit visibility requirement is harder to satisfy with a third-party black box.

## Consequences

### Positive
- QVBR encoding reduces CDN egress costs up to 30% — direct contribution to Elena's 25% reduction target
- MediaLive dual-pipeline redundancy eliminates the live-event outage risk Sofia's team currently manages manually
- Input-hours billing model makes live event costs predictable and budget-able in advance
- Eliminates custom pipeline maintenance burden from Sofia's team — net capacity recovery
- MediaLive + MediaPackage support HLS, DASH, CMAF, and Low-Latency HLS (LL-HLS) for sub-second live streaming if required

### Negative / Trade-offs
- MediaLive is AWS-native with no direct open-source equivalent — highest vendor lock-in of any component in this architecture
- Net-new skill for Sofia's team: AWS training and hands-on ramp required (estimated 3–5 weeks)
- MediaLive channel startup time (60–90 seconds) requires pre-warming for live events — operational runbook change for the team
- [ASSUMPTION: Custom pipeline's specific codec outputs and DRM integration requirements are compatible with MediaConvert — verify with Sofia's team during Phase 2 planning]

### Risks
- [RISK: DRM and content licensing architecture unknown — if the custom pipeline has bespoke DRM integration (Widevine, PlayReady, FairPlay), MediaPackage's DRM integration must be validated against current licence server endpoints. Mitigation: audit DRM integration in Phase 1 before Phase 2 cutover.]
- [RISK: Content format compatibility — existing encoded content in S3/on-prem may not be compatible with MediaPackage packaging without re-transcoding. Mitigation: sample-test existing content against MediaConvert before committing to Phase 2 timeline.]

## Review Triggers
- If DRM integration complexity is higher than anticipated, Phase 2 timeline extends
- If live event volume grows to require more than 20 concurrent MediaLive channels, evaluate AWS Elemental Link and multi-channel pricing
- If the team expresses strong preference to retain a specific codec pipeline component, re-evaluate hybrid approach
