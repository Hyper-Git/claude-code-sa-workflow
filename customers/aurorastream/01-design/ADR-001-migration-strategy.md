# ADR-001: Migration Strategy — Strangler-Fig Phased Decomposition
**Date:** 2026-05-19
**Status:** Proposed
**Deciders:** SA + Elena Markovic (CTO), Sofia Nguyen (Engineering Lead)

## Context
AuroraStream runs a legacy Java monolith on-premises with PostgreSQL, Redis, a custom transcoding pipeline, manual CI/CD, no IaC, and no DR strategy. Sofia's team of 12 engineers has approximately 30% capacity available for modernisation (~3–4 FTE equivalent), with the remainder consumed by BAU maintenance. Elena has signalled budget is tight until Q4 2026, requiring visible wins before October. A big-bang migration is not feasible given these constraints — a strategy is needed that delivers operational relief immediately while progressively replacing legacy components.

## Decision
We will use a strangler-fig phased decomposition strategy: migrate the data and CI/CD foundations first (Phase 1, 90 days), then extract the media pipeline (Phase 2), then incrementally decompose the monolith into ECS Fargate services over 12–16 months, decommissioning the monolith as each service is extracted.

## Rationale
Sofia's "we can't take on a migration that doubles our workload" constraint eliminates any strategy that requires running two full stacks simultaneously from day one. The strangler-fig pattern allows each component to be migrated and validated before the next begins, so the legacy system remains live and revenue-generating throughout. Elena's requirement for board-reportable wins before Q4 is met by Phase 1 (IaC, CI/CD, observability) producing concrete, measurable outcomes — ending Sofia's "every deployment is a gamble" — within 90 days without requiring budget capital from the Q4 opening.

## Alternatives Considered

### Big-Bang Migration
- **Why rejected:** Requires the full 12-person team to split between keeping the legacy platform running and building the new one simultaneously. At 30% capacity, this is not deliverable without significant burnout risk. A single failed deployment during the cutover window would cause a production outage with no rollback path. Sofia's team explicitly identified this risk and the engagement constraints rule it out.

### Lift-and-Shift (Option A)
- **Why rejected:** Moving the monolith to EC2 as-is deposits the same brittle, manually-deployed application in a new location. It satisfies Elena's cost control and Ravi's data residency requirements but gives Elena no modernisation narrative for her board, leaves Sofia's team managing the same deployment risk indefinitely, and forecloses the architectural improvements that justify the migration effort.

## Consequences

### Positive
- Phase 1 delivers operational relief (CI/CD, observability) within 90 days — visible progress before Q4 budget opens
- Legacy platform remains live and generating revenue throughout the migration
- Each phase is independently valuable; the engagement can pause between phases if budget or capacity requires
- Risk is contained to one component at a time

### Negative / Trade-offs
- Dual-running legacy and new components increases operational overhead during transition (typically months 4–12)
- Full modernisation takes 12–16 months; Elena will need to manage board expectations for a multi-phase timeline
- Each service extraction requires an Anti-Corruption Layer (ACL) to mediate between old and new — adds engineering effort per extraction

### Risks
- [RISK: Knowledge concentration — 1–2 engineers likely hold most monolith knowledge. If those people are unavailable during migration, phases stall. Mitigation: document monolith service boundaries in Phase 1; pair new engineers with monolith owners on each extraction.]
- [RISK: Scope creep during decomposition — teams tend to over-engineer extracted services. Mitigation: each extracted service must match the monolith's existing behaviour before adding new features.]

## Review Triggers
- If RTO/RPO requirements (currently unknown) demand active-active DR from day one, Phase 1 scope expands significantly
- If Q4 budget does not open as expected, Phase 3+ may need to pause — strangler-fig accommodates this gracefully
- If Sofia's team loses key personnel, phase timing must be reassessed
