# ADR-002: Compute Strategy — ECS Fargate for Extracted Microservices
**Date:** 2026-05-19
**Status:** Proposed
**Deciders:** SA + Sofia Nguyen (Engineering Lead), Elena Markovic (CTO)

## Context
As the strangler-fig decomposition extracts services from the Java monolith, a compute platform must be chosen for those services. The team of 12 engineers has no Kubernetes or container orchestration experience and currently deploys manually. Sofia has made clear that any new platform must not "double the workload" — operational simplicity is a hard constraint. The EC2 monolith will be retained in Phase 1 for the legacy application, so the compute decision applies to newly extracted services from Phase 3 onwards.

## Decision
We will use AWS ECS Fargate for all extracted microservices: serverless containers that abstract away EC2 instance management, cluster node sizing, and OS patching, requiring no Kubernetes knowledge to operate.

## Rationale
Sofia's team has zero container orchestration experience. EKS (Kubernetes) requires 6–9 months of ramp time before a team is confident managing production clusters — on 12 engineers at 30% capacity, that ramp would consume the entire Phase 3 timeline before a single service is extracted. Fargate eliminates the EC2 node management overhead entirely: the team defines task definitions and scales on demand without sizing node groups, managing cluster upgrades, or writing Kubernetes YAML. Docker experience is the only prerequisite — achievable in a 2–4 week ramp. The Phase 1 CI/CD foundation (CodePipeline + ECR) will build containerisation muscle before Fargate services are needed in Phase 3, sequencing the skill build correctly.

## Alternatives Considered

### Amazon EKS (Kubernetes)
- **Why rejected:** Sofia's team has no Kubernetes experience and explicitly flagged complexity as a workload risk. EKS requires managing node groups, cluster upgrades, networking (CNI), ingress controllers, and Helm chart operations. A 12-person team at 30% capacity managing a live migration cannot absorb a Kubernetes learning curve without risking delivery failure. EKS becomes viable when the team grows or when a dedicated platform engineering function exists — neither is true today.

### EC2 Auto Scaling Groups
- **Why rejected:** Continuing on EC2 for extracted services replicates the operational overhead the migration is designed to eliminate — AMI management, OS patching, capacity planning, and the manual deployment practices Sofia described as "a gamble." It also forecloses the scaling efficiency and deployment simplicity that justify extracting services in the first place.

### AWS Lambda (serverless functions)
- **Why rejected:** The extracted services include stateful streaming metadata, content catalogue APIs, and authentication — workloads with sustained concurrency profiles that do not fit Lambda's invocation model well. Lambda cold starts are a user-experience liability for a streaming platform where startup latency is already a pain point. Additionally, the team has no serverless experience, making Lambda a fourth new paradigm (alongside IaC, containers, and Aurora) to absorb during an already-constrained migration.

## Consequences

### Positive
- No EC2 node management, OS patching, or cluster upgrade overhead for Sofia's team
- Auto-scales per service independently — live-event traffic spikes handled without manual intervention
- Blue/green deployments via CodeDeploy eliminate the "every deployment is a gamble" risk from Phase 3 onwards
- Fargate task definitions are transferable to EKS later if the team grows and wants to consolidate on Kubernetes

### Negative / Trade-offs
- Fargate is more expensive per vCPU-hour than equivalent EC2 Reserved Instances — the simplicity premium is real, estimated 15–30% higher compute cost vs. right-sized EC2
- Fargate task startup time (10–30 seconds for a new task) is longer than scaling an existing EC2 ASG — acceptable for most workloads but requires pre-scaling for known live-event windows
- Visibility into container-level metrics requires CloudWatch Container Insights (additional cost)

### Risks
- [RISK: Docker experience gap — assumption is that some team members have Docker experience. Verify with Sofia. Mitigation: Phase 1 includes a containerisation workshop as part of the CI/CD foundation work before Fargate services are needed.]
- [RISK: Task definition complexity creep — teams new to ECS tend to under-specify resource limits, leading to noisy-neighbour throttling. Mitigation: establish resource sizing standards in the first task definition and enforce via IaC review.]

## Review Triggers
- If the team hires a platform/DevOps engineer with Kubernetes experience, EKS becomes a viable migration target for the Fargate services
- If cost analysis after Phase 3 shows Fargate premium is material relative to baseline, evaluate EC2 Reserved Instances for high-utilisation services
