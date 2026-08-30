# Todo App — End-to-End DevOps Reference

A small Todo REST API used as a vehicle to demonstrate a complete, production-shaped
DevOps stack: Terraform-provisioned AWS infrastructure, a GitHub Actions CI/CD
pipeline with a manual production gate, and monitoring/logging with dashboards.
The application logic itself is intentionally trivial — the focus is the
infrastructure, automation, and operational tooling around it.

## Repository layout

```
app/                    Node.js/Express Todo API + tests + Dockerfile
infra/                  Terraform: VPC, ECS Fargate, RDS Postgres, ALB, IAM,
                        Secrets Manager, CloudWatch, backups
infra/bootstrap/        One-time Terraform state backend (S3 + DynamoDB)
.github/workflows/      CI, CD, and Terraform pipelines (GitHub Actions)
monitoring/             Prometheus + Grafana stack (local demo of dashboards/alerts)
logging/                Reference Fluent Bit config for EC2-based deployments
scripts/                RDS backup/restore helper
docker-compose.yml      Local dev stack: app + Postgres + Prometheus + Grafana
APPROACH.md             Design rationale and what was deprioritized
CHALLENGES.md           Problems hit while building this and how they were solved
```

## Architecture

```
                         Internet
                            │
                   ┌────────▼─────────┐
                   │  Application LB   │  public subnets (2 AZs)
                   │  (HTTP:80)        │  access logs → S3
                   └────────┬─────────┘
                            │
                 ┌──────────▼───────────┐
                 │   ECS Fargate service │  private app subnets (2 AZs)
                 │   (todo-api tasks)    │  autoscaled on CPU, 2–8 tasks
                 └──────────┬───────────┘
                            │ :5432 (SG-restricted)
                 ┌──────────▼───────────┐
                 │  RDS PostgreSQL        │  private db subnets (2 AZs, isolated)
                 │  Multi-AZ (prod)       │  automated + AWS Backup snapshots
                 └───────────────────────┘

  Secrets Manager  → DB credentials injected into ECS tasks at start
  CloudWatch Logs  → application logs (awslogs driver), RDS logs, VPC Flow Logs
  CloudWatch/SNS   → infra + app + DB alarms → email (or Slack via subscription)
  ECR              → container image registry, scanned on push
```

Everything lives in one VPC with three subnet tiers per AZ: **public** (ALB,
NAT gateways), **private-app** (ECS tasks — outbound internet via NAT for ECR
pulls, no inbound from the internet), and **private-db** (RDS — no route to
the internet at all).

## Setup and run

### 1. Run it locally (no AWS needed)

```bash
docker compose up --build
# API:        http://localhost:3000/api/todos
# Prometheus: http://localhost:9090
# Grafana:    http://localhost:3001  (admin/admin, or anonymous viewer access)
```

Grafana auto-provisions the Prometheus datasource and the two dashboards
under `monitoring/grafana/dashboards/`.

### 2. Run the app's test suite

```bash
cd app
npm ci
npm run lint
npm run test:unit          # mocked DB
docker run -d -e POSTGRES_PASSWORD=postgres -p 5432:5432 postgres:16-alpine
npm run test:integration   # real Postgres
```

### 3. Provision AWS infrastructure

```bash
# One-time per AWS account: create the remote state bucket + lock table
cd infra/bootstrap
terraform init
terraform apply -var="state_bucket_name=<your-unique-bucket-name>"

# Fill the resulting bucket/table names into:
#   infra/environments/staging.backend.hcl
#   infra/environments/production.backend.hcl

cd ../
terraform init -backend-config=environments/staging.backend.hcl
terraform plan  -var-file=environments/staging.tfvars
terraform apply -var-file=environments/staging.tfvars
```

The first apply deploys a placeholder container image (see
`var.container_image` default) so the ECS service has something to run
before any code has been built. Push a real image via the CD pipeline (or
manually to the `ecr_repository_url` output) and update the service.

Repeat with `environments/production.*` for production, ideally only via the
`terraform.yml` GitHub Actions workflow so the manual-approval gate applies.

### 4. Wire up CI/CD

The pipelines assume:
- An IAM role assumable via GitHub OIDC (`secrets.AWS_DEPLOY_ROLE_ARN`) — no
  long-lived AWS access keys stored in the repo.
- A `staging` GitHub Environment (no protection needed).
- A `production` GitHub Environment with **required reviewers** configured
  (Settings → Environments → production → Deployment protection rules) — this
  *is* the manual approval step for production deploys.
- `secrets.SLACK_WEBHOOK_URL` for failure notifications (optional — jobs no-op
  without it).

## Architecture decisions

- **ECS Fargate over EC2/EKS**: no hosts to patch, no cluster control plane to
  operate, and the assignment's app is simple enough that Kubernetes'
  flexibility isn't needed. Trade-off noted: EKS would make more sense if the
  team already runs multiple services and wants a shared platform.
- **Single ALB, HTTP only**: HTTPS termination needs a real domain + ACM
  certificate, out of scope for this exercise. The listener is structured so
  adding a 443 listener + redirect is a small diff (`alb.tf`).
- **RDS Postgres, not Aurora**: cheaper and simpler for a single small
  service; Aurora becomes worth it at higher scale/read-replica needs.
- **One NAT Gateway in staging, one per AZ in production**: NAT gateways are
  billed per-hour-per-gateway; staging accepts a single point of failure to
  cut cost, production does not (`single_nat_gateway` variable).
- **Partial S3 backend, bootstrapped separately**: Terraform cannot create
  the backend it stores its own state in, so `infra/bootstrap/` is a small,
  separate root module run once with local state.
- **DB credentials never in Terraform variables**: generated with
  `random_password`, stored only in Secrets Manager, and injected into the
  ECS task via the `secrets` block — never as a plaintext environment
  variable or in a `.tfvars` file.
- **CloudWatch as the AWS-native monitoring backend, Prometheus/Grafana as
  the portable one**: the app exposes `/metrics` in Prometheus format
  regardless of which stack is watching it, so the same instrumentation
  works whether it's scraped locally (`docker-compose.yml`) or the team
  later adopts a self-hosted Prometheus/Grafana in AWS instead of/alongside
  CloudWatch.

## Security considerations

- **Network isolation**: RDS sits in subnets with no route to the internet
  at all; ECS tasks are in private subnets reachable only from the ALB;
  only the ALB is internet-facing. Security groups are chained
  (ALB → ECS → RDS), each only accepting traffic from the specific group
  before it — no `0.0.0.0/0` ingress anywhere except the ALB's 80/443.
- **Least-privilege IAM**: separate ECS *execution* role (pull image, write
  logs, read the one secret it needs) and *task* role (what the app itself
  can call) instead of one broad role for both.
- **Secrets Manager, not environment variables in code/CI**: see above.
  The execution role's Secrets Manager permission is scoped to that one
  secret ARN, not `secretsmanager:*`.
- **Immutable, scanned images**: ECR repo has `image_tag_mutability =
  IMMUTABLE` and `scan_on_push`; the CD pipeline additionally runs Trivy
  against the built image and fails the pipeline on CRITICAL/HIGH findings
  before anything is pushed to a running service.
- **Encryption at rest**: RDS storage, the Terraform state S3 bucket, and
  the AWS Backup vault are all encrypted (KMS/AES-256).
- **No long-lived cloud credentials in GitHub**: CI/CD assumes an IAM role
  via OIDC (`aws-actions/configure-aws-credentials` with `role-to-assume`),
  not static access keys.
- **Deletion protection where it matters**: RDS and the ALB have
  `enable_deletion_protection`/`deletion_protection` on in production, and a
  final DB snapshot is forced on delete in production so `terraform destroy`
  cannot silently erase the last copy of data.
- **What's intentionally out of scope**: WAF, a private API (VPN/PrivateLink
  only), and HTTPS/ACM — all reasonable next steps for a real production
  system, omitted here to keep the exercise's scope bounded (noted in
  CHALLENGES.md).

## Cost optimization measures

- **Fargate over always-on EC2**: pay only for the vCPU/memory the task
  definition requests (0.25 vCPU / 512 MiB by default), no idle host capacity.
- **Autoscaling with a low floor**: 1–3 tasks in staging, 2–8 in production,
  scaling on CPU target-tracking rather than running peak capacity at all times.
- **`db.t4g.micro` (Graviton, burstable) by default**, gp3 storage with
  storage autoscaling (`max_allocated_storage`) instead of over-provisioning
  a fixed large volume up front.
- **Single shared NAT Gateway in staging** instead of one per AZ (this is the
  single biggest fixed-cost VPC line item at low traffic).
- **CloudWatch Logs / ALB access log / VPC Flow Log retention capped**
  (`log_retention_days`, defaults 14/90 days staging/production) instead of
  indefinite retention, plus S3 lifecycle expiration on access logs.
- **ECR lifecycle policy** keeps only the last 20 images per repo so storage
  cost doesn't grow unbounded across every merge to main.
- **Multi-AZ RDS only in production** (`db_multi_az`) — staging runs single-AZ
  since it doesn't need the same availability guarantee, roughly halving the
  DB cost there.

## Monitoring and logging

Two complementary stacks are provided; use either or both:

1. **AWS-native (CloudWatch)** — always on once `terraform apply` runs.
   - Two dashboards: `<project>-infra-database` (ECS CPU/memory, RDS
     CPU/storage/connections/latency) and `<project>-application` (ALB
     request count, 4xx/5xx, response-time percentiles, healthy/unhealthy
     hosts).
   - Alarms for ECS CPU/memory, ALB 5xx rate, ALB p95 latency, unhealthy
     targets, RDS CPU/storage/connections, all notifying an SNS topic
     (`alarm_notification_emails`, or subscribe a Slack webhook to the topic).
   - Log groups: `/ecs/<project>/app` (application, via `awslogs`), RDS
     `postgresql`/`upgrade` logs, `/vpc/<project>/flow-logs` (network/"system"
     level), plus ALB access logs delivered to S3.
2. **Prometheus + Grafana** (`docker-compose.yml`, `monitoring/`) — the same
   application metrics (`/metrics`: request rate, error rate, latency
   histogram) plus `node-exporter` (host CPU/memory/disk) and
   `postgres-exporter` (DB connections, cache hit ratio, transaction rate).
   Two pre-provisioned dashboards mirror the CloudWatch ones; alert rules in
   `monitoring/prometheus/alert_rules.yml` route through Alertmanager to
   Slack.

## Secret management and backup strategy

Both were implemented (the assignment asked for at least one):

- **Secrets**: `infra/secrets.tf` — DB credentials generated by Terraform
  (`random_password`), stored in AWS Secrets Manager, injected into the ECS
  task via the `secrets` block at container start. Never written to
  `.tfvars`, CI logs, or the container image.
- **Backups**: `infra/rds.tf` (automated daily snapshots, point-in-time
  recovery window) + `infra/backup.tf` (an independent AWS Backup vault/plan
  so a copy survives even if the RDS instance itself is deleted) +
  `scripts/backup_restore.sh` for on-demand manual snapshots and
  point-in-time restores.

## CI/CD pipeline

- **`ci.yml`** (every PR touching `app/**`): lint → unit tests (mocked DB) →
  integration tests (real Postgres service container) → `npm audit`
  dependency scan → `terraform fmt`/`validate`. Slack notification on any
  job failure.
- **`cd.yml`** (push to `main`): re-runs the CI suite → builds the Docker
  image → Trivy image scan (fails on CRITICAL/HIGH) → pushes to ECR →
  deploys to the `staging` ECS service automatically → deploys to
  `production` only after a human approves the `production` GitHub
  Environment.
- **`terraform.yml`**: plans infra changes on PRs touching `infra/**`,
  applies to staging automatically on merge, applies to production behind
  the same manual-approval Environment.

## What would be added with more time

Noted here per the assignment's invitation to call out good practices vs.
gaps: HTTPS/ACM + custom domain, a WAF in front of the ALB, blue/green ECS
deployments (CodeDeploy) instead of rolling updates, read replicas for RDS
at higher read load, and a proper secrets-rotation Lambda for the DB
password. See `CHALLENGES.md` for problems hit while building this and how
they were resolved.
