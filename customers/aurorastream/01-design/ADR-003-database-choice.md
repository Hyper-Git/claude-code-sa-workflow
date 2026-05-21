# ADR-003: Database Choice — Amazon Aurora PostgreSQL with Global Database
**Date:** 2026-05-19
**Status:** Proposed
**Deciders:** SA + Dr. Ravi Patel (CISO), Elena Markovic (CTO)

## Context
AuroraStream currently runs a self-managed PostgreSQL instance and Redis on-premises with no DR strategy. Dr. Ravi Patel requires all EU customer data to remain within the EEA with full audit visibility — "no black-box services." Elena requires cost predictability and a 25% infrastructure cost reduction. The database is the most critical stateful component: it holds user PII, subscription data, and content metadata, making it the primary GDPR compliance control point.

## Decision
We will use Amazon Aurora PostgreSQL (eu-west-1 primary) with Aurora Global Database configured for EU-only cross-region replication to eu-central-1, providing RPO < 1 second and RTO ~1 minute for the data layer — all within the EEA.

## Rationale
Ravi's EU data residency requirement combined with the absence of any DR strategy creates a single decision constraint: the database must be EU-resident with automated cross-region failover that never leaves the EEA. Aurora Global Database satisfies both — replication targets eu-central-1 (Frankfurt), never crossing outside the EEA, giving Ravi a documentable, auditable data residency control that survives a region failure. Aurora is PostgreSQL-wire-compatible, so Sofia's team migrates schema and application code with minimal changes (AWS DMS handles data migration). The self-managed PostgreSQL currently consumed by BAU ops work — patching, backup management, failover testing — is eliminated: Aurora handles these automatically, returning engineering capacity to Sofia's team. Aurora's Performance Insights provides the audit-level visibility Ravi requires without bespoke instrumentation.

## Alternatives Considered

### Amazon RDS for PostgreSQL (Multi-AZ, single region)
- **Why rejected:** Single-region Multi-AZ satisfies high availability within eu-west-1 but does not provide a DR target in a second EU region. If eu-west-1 suffers a prolonged regional outage, there is no automated failover path. Given AuroraStream has no DR strategy today, accepting a single-region database in the new architecture would reproduce the same gap in a managed service wrapper. Ravi flagged the absence of DR as "a problem" — this option does not resolve it.

### Self-managed PostgreSQL on EC2 (lift-and-shift)
- **Why rejected:** Preserves the full operational burden (patching, backup, replication management, failover scripting) that currently consumes engineering capacity Sofia's team cannot afford. Provides no improvement to DR posture without significant custom engineering effort. Eliminates the audit visibility and automated compliance controls that satisfy Ravi's requirements without bespoke tooling.

### Amazon DynamoDB
- **Why rejected:** AuroraStream's data model is relational — subscription records, content rights, user preferences, and billing relationships have well-defined foreign key constraints and transactional integrity requirements. DynamoDB's single-table design pattern requires a complete data model redesign that Sofia's team has no experience with and the engagement timeline does not accommodate. DynamoDB is reserved for Option C's content metadata read path at high scale, which is not selected.

## Consequences

### Positive
- EU data residency enforced at the storage layer — no replication outside EEA regardless of application behaviour
- Aurora Performance Insights + CloudTrail provide audit-ready data access logs for Ravi's compliance requirements
- Automated failover (RPO < 1 second, RTO ~1 minute) delivers the DR posture AuroraStream currently lacks entirely
- PostgreSQL wire-compatibility minimises application changes during migration
- Eliminates self-managed PostgreSQL operational overhead for Sofia's team

### Negative / Trade-offs
- Aurora Global Database is more expensive than RDS Multi-AZ (~40–60% premium for the cross-region replication component)
- Aurora-specific features (e.g. Aurora Serverless v2 autoscaling) have some differences from vanilla PostgreSQL behaviour that require testing
- Write operations must route to the primary (eu-west-1); application code must handle read/write splitting for Global Database reads

### Risks
- [RISK: Data migration downtime — migrating from self-managed PostgreSQL to Aurora requires a cutover window. Mitigation: use AWS DMS for continuous replication with minimal-downtime cutover; schedule during lowest-traffic period.]
- [RISK: RTO/RPO targets unknown — Aurora Global Database achieves RPO < 1 second / RTO ~1 minute, assumed sufficient. Verify with Elena and Ravi once targets are defined. If RTO < 30 seconds is required, active-active write forwarding must be configured, increasing complexity.]

## Review Triggers
- When RTO/RPO targets are confirmed — if targets are more aggressive than Aurora Global Database's baseline, active-active configuration or Option C's architecture may be required
- If content metadata read volume scales to tens of millions of requests/second, evaluate offloading to DynamoDB or ElastiCache for that specific access pattern
