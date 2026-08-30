# Challenges faced and resolutions

## Terraform state's chicken-and-egg problem

The main `infra/` configuration needs an S3 bucket + DynamoDB table to use as
its remote backend, but Terraform can't create the very backend it's about to
store its own state in — the backend has to exist before `terraform init` can
use it.

**Resolution:** split it into `infra/bootstrap/`, a separate root module with
its own local state, run once per AWS account to create the bucket/table.
`infra/versions.tf` then uses a *partial* `backend "s3" {}` block (no
hardcoded bucket/region) so the actual values are supplied per-environment at
init time via `-backend-config=environments/staging.backend.hcl` — this also
sidesteps having a different literal backend block per environment, which
Terraform's HCL doesn't allow to be conditional.

## CloudWatch alarms on percentile statistics

`terraform validate` rejected `statistic = "p95"` on the ALB latency alarm:

```
Error: expected statistic to be one of ["SampleCount" "Average" "Sum"
"Minimum" "Maximum"], got p95
```

AWS's `PutMetricAlarm` API splits "standard" statistics and percentile
("extended") statistics into two different arguments.

**Resolution:** switched that alarm to `extended_statistic = "p95"` instead
of `statistic`. Caught immediately because `terraform validate` was run
against every file as it was written, rather than only at the end.

## S3 lifecycle configuration provider warning

`aws_s3_bucket_lifecycle_configuration` on the ALB access-log bucket produced
a deprecation warning: a `rule` block needs exactly one of `filter` or
`prefix`, and omitting both (to mean "apply to the whole bucket") is only
tolerated today, not going forward.

**Resolution:** added an explicit empty `filter {}` to the rule so the
intent ("this rule applies bucket-wide") is unambiguous and won't break on a
future provider version.

## ALB access logs need the bucket policy to exist first

Enabling `access_logs` on `aws_lb` before the target S3 bucket has a policy
granting the ELB service account `s3:PutObject` fails at apply time — AWS
validates write access to the bucket when access logging is enabled.

**Resolution:** added an explicit `depends_on = [aws_s3_bucket_policy.alb_logs]`
on the load balancer resource so Terraform sequences bucket-policy creation
before the ALB tries to enable logging against it, rather than relying on
implicit dependency inference through the bucket name string.

## Local Node version didn't match the app's declared engine

The sandbox's Node is v18.19.1; `app/package.json` declared `"node": ">=20"`
(matching the Dockerfile's `node:20-alpine` base). `npm install` emitted
`EBADENGINE` warnings locally.

**Resolution:** left the `engines` field and Dockerfile targeting Node 20 —
that's what actually ships — and treated the local warning as informational
only, since `npm` doesn't fail the install by default (`engine-strict` is
off). Verified real behavior by also building and running the actual Docker
image (Node 20) rather than trusting the locally-run test output alone; both
passed identically.

## Verifying without a live AWS account

There was no AWS account available in this environment to actually run
`terraform apply` against. Applying blind risks infrastructure that "looks
right" in HCL but fails on real API constraints (exactly the kind of thing
the two issues above would have caused).

**Resolution:** validated everything that could be validated without cloud
credentials: `terraform fmt`, `terraform validate` (with `-backend=false`)
run against every `.tf` file as it was added, and the containerized
application layer exercised for real — `docker build`, then a live
container talking to a real `postgres:16-alpine` container, hitting
`/health/live`, `/health/ready`, `POST /api/todos`, and `GET /api/todos` —
plus the actual Jest unit and integration suites (the latter against a real
Postgres instance, not a mock) rather than only against mocked dependencies.
That covers everything except AWS-API-level correctness (IAM policy
sufficiency, exact resource attribute names accepted by the provider at
apply time), which is called out in the README as the next thing to verify
against a real account before treating this as production-ready.
