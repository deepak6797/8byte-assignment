# Bootstrap: Terraform state backend

Creates the S3 bucket (versioned, encrypted, private) and DynamoDB table used
by `infra/` as its remote state backend with locking.

Run this once per AWS account, using local state (there is no backend yet):

```bash
cd infra/bootstrap
terraform init
terraform apply -var="state_bucket_name=your-org-todo-app-tfstate"
```

Then fill in the bucket/table names in `infra/environments/*.backend.hcl` and
initialize the main configuration:

```bash
cd ../
terraform init -backend-config=environments/staging.backend.hcl
```
