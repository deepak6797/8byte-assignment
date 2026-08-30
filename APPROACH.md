# Approach

## Scope and priorities

The assignment brief explicitly said application logic doesn't matter and to
take the happy path first, so the sample app (`app/`) was kept deliberately
small: a Todo REST API with one table, chosen because it needs just enough
surface area (a DB write path, a read path, a mutation) to make the
CI/CD → build → deploy → monitor pipeline meaningful, without spending the
time budget on business logic.

Time was spent, in priority order:

1. **Infrastructure (Part 1)** — the VPC/subnet/security-group topology,
   since every other part depends on it existing and being correctly shaped
   (private DB, private app tier, public LB only).
2. **Deployment automation (Part 2)** — CI first (fast feedback, cheap to get
   right), then CD with the staged rollout and the manual production gate,
   since that's the part with the most "moving pieces to wire together
   correctly" risk.
3. **Monitoring/logging (Part 3)** — built both an AWS-native path
   (CloudWatch, zero extra infra to run) and a portable path
   (Prometheus/Grafana via docker-compose) so the dashboards are inspectable
   locally without needing a live AWS account, while still shipping the real
   CloudWatch alarms/dashboards as Terraform-managed resources.
4. **Documentation (Part 4)** — written last but treated as a first-class
   deliverable, not an afterthought, since "explain the architecture
   decisions" is graded as explicitly as the code.

## Key design choices and why

- **ECS Fargate, not EKS.** The brief allows either. EKS's value is a shared
  multi-team platform and Kubernetes-ecosystem tooling; neither applies to a
  single small service, and it adds a control plane to operate/pay for.
  Fargate gets container orchestration, rolling deploys, and autoscaling
  without host management.
- **One Terraform root module, parameterized by environment tfvars**, rather
  than a reusable module + per-env wrapper. For a two-environment (staging/
  production) setup this is the option with the least indirection to read;
  a `modules/` split would earn its complexity at 3+ environments or if the
  same stack were reused across unrelated projects.
- **State backend bootstrapped separately** (`infra/bootstrap/`). This is the
  standard resolution to Terraform's chicken-and-egg problem (it can't create
  the S3 bucket/DynamoDB table it then uses to store its own state) and is
  called out explicitly rather than left implicit, since it's the part most
  likely to trip someone up on first run.
- **Both secret management AND backup strategy implemented**, though the
  brief only required one — they were both small enough to include given the
  infrastructure was already being built with RDS + Secrets Manager in play,
  and skipping one would have left an obvious gap in "security
  considerations" (secrets) or "durability" (backups).
- **Manual production approval via GitHub Environments' required-reviewers
  feature**, rather than a bespoke "wait for a Slack thumbs-up" step. It's
  the built-in mechanism GitHub Actions provides for exactly this, shows up
  natively in the Actions UI as a pending approval, and needs no extra
  infrastructure (bot, webhook receiver) to implement.
- **Trivy for both dependency and image scanning**, `npm audit` for the
  Node-specific dependency check in CI. One tool covers the container-image
  scan requirement without adding a second vendor/service to configure.

## What was intentionally left out (and why)

- **HTTPS/ACM and a custom domain** — needs a real registered domain to
  demonstrate meaningfully; the listener is structured so adding a 443
  listener is a small, clearly-marked diff in `alb.tf`.
- **A reusable Terraform module abstraction** — see above; not worth the
  indirection at this scale, would revisit if a third environment or a
  second service appeared.
- **Kubernetes/EKS** — see ECS vs EKS above.
- **A managed alerting SaaS (PagerDuty, Opsgenie)** — SNS → email and an
  Alertmanager → Slack route cover the "notify on failure" requirement
  without adding an external paid dependency for an assignment.
