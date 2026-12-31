# IAM role for AWS Backup service
resource "aws_iam_role" "backup_service_role" {
  name = "${var.vault_name}-backup-service-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "backup.amazonaws.com"
        }
      }
    ]
  })

  tags = merge(
    var.tags,
    {
      Name = "${var.vault_name}-backup-service-role"
    }
  )
}

# Attach the AWS managed policy for backup service
resource "aws_iam_role_policy_attachment" "backup_service_policy" {
  role       = aws_iam_role.backup_service_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

# Additional policy required for backing up S3
resource "aws_iam_role_policy_attachment" "backup_s3_backup_policy" {
  role       = aws_iam_role.backup_service_role.name
  policy_arn = "arn:aws:iam::aws:policy/AWSBackupServiceRolePolicyForS3Backup"
}

# Attach restore policy if needed
resource "aws_iam_role_policy_attachment" "backup_restore_policy" {
  role       = aws_iam_role.backup_service_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores"
}

# AWS Backup's default service role. The org SCP Deny-Snapshot-And-Backup-Deletion exempts only
# role/service-role/AWSBackupDefaultServiceRole, so lifecycle deletion of recovery points
# (ec2:DeleteSnapshot) is denied when the selection uses any other role. Opt in per environment.
resource "aws_iam_role" "default_service_role" {
  count = var.use_aws_default_service_role ? 1 : 0

  name = "AWSBackupDefaultServiceRole"
  path = "/service-role/"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "backup.amazonaws.com"
        }
      }
    ]
  })

  tags = merge(
    var.tags,
    {
      Name = "AWSBackupDefaultServiceRole"
    }
  )
}

resource "aws_iam_role_policy_attachment" "default_service_role_backup" {
  count = var.use_aws_default_service_role ? 1 : 0

  role       = aws_iam_role.default_service_role[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

resource "aws_iam_role_policy_attachment" "default_service_role_restore" {
  count = var.use_aws_default_service_role ? 1 : 0

  role       = aws_iam_role.default_service_role[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores"
}

locals {
  selection_role_arn = var.use_aws_default_service_role ? aws_iam_role.default_service_role[0].arn : aws_iam_role.backup_service_role.arn
}

resource "aws_backup_vault" "this" {
  name          = var.vault_name
  kms_key_arn   = var.kms_key_arn
  force_destroy = false

  tags = merge(
    var.tags,
    {
      Name = var.vault_name
    }
  )
}

resource "aws_backup_plan" "daily" {
  name = "${var.vault_name}-daily-plan"

  rule {
    rule_name         = "${var.vault_name}-daily-rule"
    target_vault_name = aws_backup_vault.this.name
    schedule          = var.daily_schedule

    lifecycle {
      delete_after = var.daily_retention
    }

    recovery_point_tags = var.tags
  }

  advanced_backup_setting {
    backup_options = {
      WindowsVSS = var.windows_vss
    }
    resource_type = "EC2"
  }

  tags = merge(
    var.tags,
    {
      Name = "${var.vault_name}-daily-plan"
    }
  )
}

# Create backup selections for daily plan
resource "aws_backup_selection" "daily" {
  name         = "${var.vault_name}-daily-selection"
  plan_id      = aws_backup_plan.daily.id
  iam_role_arn = local.selection_role_arn

  depends_on = [
    aws_iam_role_policy_attachment.backup_service_policy,
    aws_iam_role_policy_attachment.default_service_role_backup,
  ]

  selection_tag {
    type  = "STRINGEQUALS"
    key   = "daily_backups"
    value = "true"
  }
}

resource "aws_backup_plan" "weekly" {
  name = "${var.vault_name}-weekly-plan"

  rule {
    rule_name         = "${var.vault_name}-weekly-rule"
    target_vault_name = aws_backup_vault.this.name
    schedule          = var.weekly_schedule

    lifecycle {
      delete_after = var.weekly_retention
    }

    recovery_point_tags = var.tags
  }

  advanced_backup_setting {
    backup_options = {
      WindowsVSS = var.windows_vss
    }
    resource_type = "EC2"
  }

  tags = merge(
    var.tags,
    {
      Name = "${var.vault_name}-weekly-plan"
    }
  )
}

# Create backup selections for weekly plan
resource "aws_backup_selection" "weekly" {
  name         = "${var.vault_name}-weekly-selection"
  plan_id      = aws_backup_plan.weekly.id
  iam_role_arn = local.selection_role_arn

  depends_on = [
    aws_iam_role_policy_attachment.backup_service_policy,
    aws_iam_role_policy_attachment.default_service_role_backup,
  ]

  selection_tag {
    type  = "STRINGEQUALS"
    key   = "weekly_backups"
    value = "true"
  }
}

