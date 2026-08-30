# Backup strategy: RDS already takes automated daily snapshots (rds.tf), but
# those live only as long as the instance/retention window and are deleted
# with `terraform destroy` unless deletion_protection is on. AWS Backup adds
# an independent, centrally-managed vault with its own retention and
# encryption, decoupled from the RDS resource's lifecycle - so a snapshot
# still exists even if the instance itself is deleted by mistake.

resource "aws_kms_key" "backup" {
  description             = "KMS key for ${local.name_prefix} AWS Backup vault"
  deletion_window_in_days = 7
  enable_key_rotation     = true
}

resource "aws_backup_vault" "main" {
  name        = "${local.name_prefix}-backup-vault"
  kms_key_arn = aws_kms_key.backup.arn
}

resource "aws_backup_plan" "main" {
  name = "${local.name_prefix}-backup-plan"

  rule {
    rule_name         = "daily"
    target_vault_name = aws_backup_vault.main.name
    schedule          = "cron(0 4 * * ? *)" # 04:00 UTC daily, outside backup_window above
    start_window      = 60
    completion_window = 180

    lifecycle {
      delete_after = var.environment == "production" ? 35 : 14
    }
  }
}

data "aws_iam_policy_document" "backup_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["backup.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "backup" {
  name               = "${local.name_prefix}-backup-role"
  assume_role_policy = data.aws_iam_policy_document.backup_assume_role.json
}

resource "aws_iam_role_policy_attachment" "backup_managed" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

resource "aws_backup_selection" "rds" {
  name         = "${local.name_prefix}-rds-selection"
  plan_id      = aws_backup_plan.main.id
  iam_role_arn = aws_iam_role.backup.arn

  resources = [aws_db_instance.main.arn]
}
