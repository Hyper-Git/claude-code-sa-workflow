# CTO Skeptic Challenge Q&A: AuroraStream Entertainment
**Date:** 2026-05-21
**Architecture:** Option B — Strangler-Fig Modernisation (ECS Fargate)
**Validator:** CTO Red-Team Agent
**Status:** Draft — Gate 3 human review required

> These are the hardest questions Elena Markovic, Dr. Ravi Patel, and Sofia Nguyen are likely to ask. Each answer is prepared — but the SA should rehearse delivering them conversationally, not reading from a script. The goal is to show that the SA has already thought through the objection, not just that an AI generated a response.

---

## Elena Markovic (CTO) — Cost & Business Outcomes

---

### Q1: "You're telling me costs will go up in months 4–6 before they go down. How is that not the exact cloud bill problem I came to you to fix?"

**The concern:** Elena's mandate is cost predictability. A temporary cost increase during transition sounds exactly like the "runaway cloud bill" she fears.

**Prepared answer:**
"It's a fair challenge, and I want to be direct about it: yes, there's a transition period where you'll run the old monolith and new services simultaneously, and the bill will be higher for roughly 6–9 months. Here's why that's different from what you've experienced before.

First, it's planned and budgeted — we're modelling it now, before you commit. You'll see the projected cost per month on a slide before Phase 1 starts, with the date it resolves. Second, it's bounded — we cap the dual-running period by decommissioning each old component as soon as its replacement is proven. You're not paying for both forever. Third, the unpredictability that's burned you before was live-event spikes with no warning. We're replacing that with MediaLive input-hours billing, where you can calculate exact event costs in advance, and AWS Budgets alerts at 80% and 100% thresholds so nothing is a surprise.

The transition bump is the cost of doing this safely. The alternative — moving everything in one go — is what creates the runaway scenario."

---

### Q2: "You're quoting me $6,650–$17,700 a month. That's a 2.7x range. How can I take that to the board as a cost estimate?"

**The concern:** Ranges this wide are not defensible in board-level budget presentations.

**Prepared answer:**
"You're right, and I want to address that directly. The range is wide for two reasons: we don't yet have your peak concurrent stream numbers from Sofia's team, and we don't have your current infrastructure cost baseline. Those two inputs would narrow the range to roughly ±20%.

Here's what I'd suggest: before the board presentation, we get Sofia to give us even a rough peak concurrency figure — even 'under 100,000 or over 500,000' is enough to anchor the estimate. And if you can give me a ballpark monthly infrastructure cost — even just 'between $20K and $80K' — I can model the 25% reduction story with specifics rather than a proxy assumption. I'd rather have a tighter estimate before you take this to the board than present a range that invites challenges."

---

### Q3: "You're saying 25% cost reduction. What exactly are you cutting, and what happens if you're wrong?"

**The concern:** The ROI story for Elena's board depends on this number.

**Prepared answer:**
"The 25% comes from three levers. First, QVBR encoding in MediaConvert reduces your CDN egress costs by up to 30% versus fixed-bitrate encoding — that's measurable from day one in Phase 2. Second, Aurora and ElastiCache Serverless eliminate the operational overhead of self-managed PostgreSQL and Redis — that's ops labour hours converted to engineering capacity. Third, Reserved Instances for your baseline Aurora workload save 30–40% on that component versus on-demand.

If we're wrong about the absolute percentage, it's most likely because your current baseline is lower than our mid-market proxy assumed — in which case the 25% in absolute dollars is smaller, but the efficiency gains are real. The scenario where we fail to reduce costs at all requires current spend to be under ~$10K/month, which would make you a very small platform. The lever that's most at risk is the CDN egress savings — if your current CDN is already well-optimised, the baseline for that comparison is lower. That's a known risk and it's why I want your current monthly cost figure before we commit to the headline number."

---

### Q4: "What's the ROI story for the board? Phase 1 is $40K–$60K and you're delivering CI/CD and observability. That's engineering hygiene, not a business outcome."

**The concern:** Elena needs board-reportable wins by Q4, not infrastructure plumbing.

**Prepared answer:**
"Phase 1 delivers three things the board cares about, framed correctly.

First: Sofia said 'every deployment is a gamble.' That gamble has a cost — if a bad deployment takes down streaming for even 30 minutes during a live event, the reputational damage and subscriber churn is measurable. Phase 1 eliminates that risk class. Frame it as: 'We have moved from deployment roulette to a tested, automated pipeline with rollback capability.'

Second: CloudTrail and AWS Config give Ravi a compliance dashboard for the first time. If you're in any certification process — SOC 2, ISO 27001, or heading toward PCI DSS — Phase 1 builds the audit evidence trail. That's a board-level risk reduction.

Third: Cost Explorer tagging goes live in Phase 1. For the first time, you'll know exactly what each service costs in real time — including live event costs as they happen. That's the first step to the 25% reduction story: you can't cut what you can't see.

Phase 1 is the foundation that makes every subsequent board-reportable win possible. Frame it as 'Phase 1 gives us the instrumentation and control plane to prove every subsequent claim.' That's different from engineering hygiene."

---

## Dr. Ravi Patel (CISO) — Security & Compliance

---

### Q5: "You're telling me EU data residency is enforced. That's exactly what the last vendor told me before customer data ended up in US-East. What's actually different this time?"

**The concern:** Ravi has been burned by a prior incident. He will treat every assurance as a claim to be disproved.

**Prepared answer:**
"I want to answer this differently than the last vendor did. I'm not going to tell you 'we have policies in place.' I'm going to show you the technical controls that make the policy violation impossible.

First: AWS Service Control Policies at the organisation level restrict all API calls — including your own developers — to eu-west-1 and eu-central-1 only. You cannot create a resource in us-east-1 even if you try. That's not a policy you can accidentally bypass.

Second: KMS Customer Managed Keys are single-region, scoped to eu-west-1. Data encrypted with those keys is mathematically undecryptable by any service running outside eu-west-1 — not a configuration option, a cryptographic guarantee.

Third: Aurora Global Database replication is configured for EU-only — eu-west-1 to eu-central-1. There is no replication path to any non-EU region. We're documenting that configuration in ADR-006 with the exact API parameters, so your team can verify it independently.

I'd like to schedule a dedicated session where I walk you through the data flow document — every data type, where it lives, which key encrypts it, where it transits. I want you in that review before Phase 2 begins, not as a late-stage approver. That's how we avoid repeating the prior incident."

---

### Q6: "What are the 'black box' services in this architecture? You know I won't accept anything I can't audit."

**The concern:** Ravi explicitly requires audit visibility. Any managed service he can't inspect is a veto.

**Prepared answer:**
"Let me go through each managed service and what you can see.

CloudFront: S3 access logs per request, CloudTrail API events for all distribution changes, WAF logs for every request inspected. No black box.

MediaLive and MediaPackage: CloudTrail logs every API action. MediaLive produces event logs for every encoding operation. You can see who started a channel, when, and what configuration was used.

Aurora PostgreSQL: Aurora audit log (via parameter group) captures every SQL statement. CloudTrail captures every RDS API call. Aurora Performance Insights shows every query in flight. Ravi, this is more visibility than you get from self-managed PostgreSQL with pg_audit.

ECS Fargate: CloudWatch Container Insights captures CPU, memory, and network per task. AWS X-Ray traces every request across service boundaries. VPC Flow Logs capture every network connection at the ENI level.

The one area where I'd flag nuance: ECS Fargate abstracts the underlying EC2 host — you don't have SSH access to the node running your container. But you have full visibility into what the container does. If your policy requires host-level access, we should discuss whether EC2-backed ECS is needed for specific sensitive services."

---

### Q7: "You've deferred WAF to Phase 5. That's 12–16 months. What's protecting the platform in the meantime?"

**The concern:** Ravi will spot the Phase 5 WAF placement as a gap.

**Prepared answer:**
"You're right to flag that, and I want to change the recommendation based on your challenge. WAF should move to Phase 2 — not Phase 5.

Here's the logic: WAF in front of CloudFront costs roughly $50–$150 per month with managed rule groups for OWASP Top 10. The reason it was deferred was to keep Phase 1 scope tight, but that reasoning doesn't hold against the risk of running a public API Gateway without WAF for over a year.

What's protecting the platform in Phase 1: Security Groups restrict inbound traffic to the ALB only; IAM restricts who can modify infrastructure; GuardDuty monitors for anomalous API behaviour; the monolith isn't directly internet-exposed — it's behind the ALB with private subnet placement. That's a reasonable posture for Phase 1 when the monolith isn't materially changed. But as soon as API Gateway is live in Phase 3, WAF is mandatory. I'd recommend Phase 2 to give yourself runway."

---

## Sofia Nguyen (Engineering Lead) — Team Capacity & Workload

---

### Q8: "You're asking my team to learn Terraform, ECS Fargate, Aurora, MediaLive, and run a migration — simultaneously. Where exactly does this fit in my 30% capacity?"

**The concern:** Sofia's credibility depends on not committing her team to something undeliverable.

**Prepared answer:**
"That's the right question to ask before signing up, not after. Here's how I'd sequence this so the learning curve doesn't hit all at once.

Phase 1 is 10–12 weeks at 3–4 FTE. The new skills in Phase 1 are: Terraform (started with VPC and IAM — the simplest resources before touching stateful services) and CodePipeline (low learning curve, well-documented). Aurora migration uses AWS DMS which is managed — your team configures it, not operates it. The monolith goes on EC2 in Phase 1 — same Java, different infrastructure. No containers yet.

Containers come in Phase 3 — by which point the team has 6 months of IaC experience and the monolith is stable. We also recommend a 2-week containerisation workshop before Phase 3 begins, with an AWS partner running it rather than your team self-teaching under delivery pressure.

MediaLive is net-new and the most complex new skill. That's why Phase 2 has an external partner resource — 1–2 people from AWS ProServe or an SI partner who have done MediaLive cutover before. Your team observes and operates, not builds from scratch.

At no point are all five new skills active simultaneously. The phasing is specifically designed so that each phase introduces one or two new skills, not five."

---

### Q9: "What happens if Phase 1 runs over? Does that blow up the whole timeline?"

**The concern:** Sofia has been handed ambitious timelines before that caused burnout.

**Prepared answer:**
"Phase 1 has slack built in for exactly this reason. The 90-day target is aggressive-but-achievable — the 10–12 week estimate gives 2 weeks of buffer, and Phase 1 doesn't have external dependencies that cascade immediately.

If Phase 1 runs 2–4 weeks over: Phase 2 (media pipeline) starts later. This is the phase with the external partner resource, so the critical path is primarily external, not your team. Phase 2 delay does not push Q4 at risk — Phase 1 needs to complete by roughly end of July for Phase 2 to deliver before Q4.

If Phase 1 runs significantly over (more than 4 weeks): we have a scope conversation. Phase 1 scope is already modular — if IaC ramp takes longer than expected, we defer some IaC coverage to Phase 2 rather than holding up the CI/CD and observability deliverables. Phase 1 has a clear minimum viable scope (CI/CD, CloudTrail, Aurora migration) and an extended scope (full Terraform module coverage, all observability dashboards). We protect the minimum viable scope first.

What I'd ask from you: a weekly check-in on Phase 1 velocity, starting in week 2. If there's a signal by week 4 that the pace is off, we adjust scope then — not in week 10."

---

### Q10: "You've described a 12–16 month migration. My team has BAU to run. Who's doing BAU while we're rebuilding the platform?"

**The concern:** Sofia's team will burn out if modernisation is added on top of BAU without explicit capacity allocation.

**Prepared answer:**
"This is the most important operational question in the engagement, and I want to give you an honest answer rather than a reassuring one.

The 3–4 FTE on migration phases means 8–9 FTE remain on BAU. At 30% available for migration, that math works — barely. What it does not survive is: a major production incident during migration that pulls the migration team back to BAU fire-fighting; scope additions to any phase that haven't been traded against BAU capacity; or the migration team being the same people who carry on-call rotation.

The protection mechanisms I'd recommend: first, establish explicit migration team rotation — the 3–4 FTE on migration should have reduced or zero on-call burden during their migration window. Second, any scope addition to a phase requires explicit SA + Sofia sign-off, with a BAU impact assessment. Third, we add a monthly capacity review — if BAU incidents are consuming more than expected, migration phases slow, not the team.

I'd rather have this conversation now and right-size the plan than have you discover the gap in month 4 when morale is already stretched."

---

## Cross-Cutting Challenges

---

### Q11: "What's your exit strategy if AWS changes pricing, changes a service, or this doesn't work out?"

**The concern:** Vendor lock-in risk, particularly given AWS's market position.

**Prepared answer:**
"Option B has moderate lock-in — less than Option C, more than Option A. Let me be specific about where it's real and where it's portable.

Portable: Your Java monolith, once containerised on Fargate, runs on any container platform with modest changes — GCP Cloud Run, Azure Container Instances. PostgreSQL on Aurora uses standard SQL — schema migration to another PostgreSQL host is straightforward. Terraform is cloud-agnostic IaC — modules may need AWS-specific resource changes, but the structure and workflow are portable.

Real lock-in: MediaLive and MediaConvert have no direct equivalents in scale on other clouds. If you need to exit AWS media services, the replacement is self-managed transcoding or a third-party managed video platform (Bitmovin, Mux, Wowza). That's a real switching cost — probably 3–6 months of engineering work. ElastiCache Serverless is AWS-native; ElasticSearch has portability, ElastiCache Serverless less so.

The mitigation: your business logic and your data are portable. The media processing layer is the lock-in concentration point. If AWS pricing becomes untenable, a targeted migration of the media pipeline is a defined project, not a full platform rebuild."

---

### Q12: "What are the top three things that could cause this project to fail?"

**The concern:** Any SA who doesn't volunteer risks isn't trustworthy.

**Prepared answer:**
"I'd rather tell you now than have you discover them in month 8.

First: RTO/RPO targets are unresolved. We've assumed Aurora Global Database DR (RTO ~1 minute for the data layer) is sufficient. If your actual RTO requirement for the streaming platform is under 15 minutes for the application tier — not just the database — Phase 1 scope and cost increase materially. We need that answer before execution planning.

Second: the monolith knowledge risk. If one or two engineers hold most of the monolith's institutional knowledge and either leave or are unavailable during Phase 3 service extraction, the extraction stalls. The mitigation is documenting service boundaries in Phase 1 — but this only works if those engineers are available for the documentation work. Sofia, this is your highest-risk single point of failure and I'd want to address it explicitly before Phase 1 starts.

Third: the data residency assumption at the CDN layer. If personalised content manifests or authentication tokens contain user PII, the 'stateless edge' architecture that separates EU data residency from global CDN delivery breaks. Ravi needs to review the data classification before Phase 2. If we discover PII at the edge after Phase 2 CDN cutover, the remediation is disruptive."
