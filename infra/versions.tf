terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.60"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Remote state with locking. This is a *partial* backend config on purpose:
  # the bucket/table are created once via bootstrap/ (see bootstrap/README.md)
  # before this backend can be used - Terraform cannot create the backend it
  # is about to store its own state in. Per-environment values are supplied
  # at `terraform init` time, e.g.:
  #   terraform init -backend-config=environments/staging.backend.hcl
  backend "s3" {
    encrypt = true
  }
}
