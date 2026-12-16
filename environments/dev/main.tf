module "backup" {
  source = "../../modules/backup"

  vault_name  = var.backup_vault_name
  kms_key_arn = var.kms_key_arn

  daily_schedule  = var.daily_schedule
  daily_retention = var.daily_retention

  weekly_schedule  = var.weekly_schedule
  weekly_retention = var.weekly_retention

  windows_vss = var.windows_vss

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "cloudwatch_agent" {
  role       = "AWSApplicationMigrationLaunchInstanceWithSsmRole"
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

# Covers instances adopted from MGN via import, which never call ec2-workload
# and so never get its per-instance association.
resource "aws_ssm_association" "cloudwatch_agent" {
  name = "AWSQuickSetupType-InstallAndManageCloudWatchAgent"

  targets {
    key    = "tag-key"
    values = ["AWSApplicationMigrationServiceSourceServerID"]
  }

  parameters = {
    isInstall                     = "true"
    isConfigure                   = "true"
    optionalConfigurationSource   = "default"
    optionalConfigurationLocation = ""
  }

  tags = var.tags

  depends_on = [aws_iam_role_policy_attachment.cloudwatch_agent]
}

module "cloudwatch_alerts" {
  source = "../../modules/cloudwatch-alerts"

  name = "dev"

  notification_channels = var.cloudwatch_alerts_notification_channels

  tags = var.tags
}

# mgn-test-sg is created by MGN and not managed here; this only adds ICMP so on-prem can ping.
# Same on-prem CIDRs as environments/ad (ad_security_groups.on_prem).
resource "aws_vpc_security_group_ingress_rule" "mgn_test_sg_icmp" {
  for_each = toset(["10.168.0.0/16", "10.68.0.0/16"])

  security_group_id = "sg-01088e3be56d47a72"
  description       = "ICMP from on-prem ${each.value}"
  ip_protocol       = "icmp"
  from_port         = -1
  to_port           = -1
  cidr_ipv4         = each.value

  tags = merge(var.tags, { Name = "mgn-test-sg-icmp" })
}

# Same unmanaged mgn-test-sg as above; this only adds SMB so PDQ can deploy to the hosts.
resource "aws_vpc_security_group_ingress_rule" "mgn_test_sg_smb" {
  for_each = toset(["10.168.0.0/16", "10.68.0.0/16"])

  security_group_id = "sg-01088e3be56d47a72"
  description       = "SMB (PDQ) from on-prem ${each.value}"
  ip_protocol       = "tcp"
  from_port         = 445
  to_port           = 445
  cidr_ipv4         = each.value

  tags = merge(var.tags, { Name = "mgn-test-sg-smb" })
}

# Same unmanaged mgn-test-sg as above; RPC so PDQ (cs-remote3 only) can deploy and patch.
resource "aws_vpc_security_group_ingress_rule" "mgn_test_sg_pdq_rpc" {
  for_each = {
    "135"         = { from_port = 135, to_port = 135, description = "RPC endpoint mapper (PDQ) from cs-remote3" }
    "49152-65535" = { from_port = 49152, to_port = 65535, description = "RPC dynamic ports (PDQ) from cs-remote3" }
  }

  security_group_id = "sg-01088e3be56d47a72"
  description       = each.value.description
  ip_protocol       = "tcp"
  from_port         = each.value.from_port
  to_port           = each.value.to_port
  cidr_ipv4         = "10.168.70.104/32"

  tags = merge(var.tags, { Name = "mgn-test-sg-pdq-rpc" })
}

resource "aws_instance" "s_emts01_dat1_w" {
  ami           = "ami-0f534974106934085"
  instance_type = "m5.2xlarge"
  tags = {
    "AWSApplicationMigrationServiceManaged"        = "mgn.amazonaws.com"
    "AWSApplicationMigrationServiceSourceServerID" = "s-3e6cb339dc9038f9d"
    "Name"                                         = "s-emts01-dat1-w"
    "map-migrated"                                 = "mig5T578AWUOW"
    "mgn.amazonaws.com-job"                        = "mgnjob-3b391e544d4c43fff"
    "mgn.amazonaws.com-source-server"              = "s-3e6cb339dc9038f9d"
    "pbs:billing:environment"                      = "Dev"
    "pbs:billing:owner"                            = "Poonam-Singh"
    "pbs:billing:product"                          = "Ready-API"
  }
  tags_all = {
    "AWSApplicationMigrationServiceManaged"        = "mgn.amazonaws.com"
    "AWSApplicationMigrationServiceSourceServerID" = "s-3e6cb339dc9038f9d"
    "Name"                                         = "s-emts01-dat1-w"
    "map-migrated"                                 = "mig5T578AWUOW"
    "mgn.amazonaws.com-job"                        = "mgnjob-3b391e544d4c43fff"
    "mgn.amazonaws.com-source-server"              = "s-3e6cb339dc9038f9d"
    "pbs:billing:environment"                      = "Dev"
    "pbs:billing:owner"                            = "Poonam-Singh"
    "pbs:billing:product"                          = "Ready-API"
  }
}

import {
  to = aws_instance.s_emts01_dat1_w
  id = "i-0ef056ef9a04e2c6c"
}

module "emts01_alarms" {
  source = "../../modules/instance-alarms"

  environment   = "dev"
  instance_name = "emts01"
  instance_id   = aws_instance.s_emts01_dat1_w.id
  image_id      = aws_instance.s_emts01_dat1_w.ami
  instance_type = aws_instance.s_emts01_dat1_w.instance_type
  os_family     = "windows"
  disks = [
    { drive_letter = "C:" },
    # emts01 also has a real D: data volume (labeled "App"), separate from C:.
    { label = "d", drive_letter = "D:" },
  ]

  routine_topic_arn = module.cloudwatch_alerts.sns_topic_arns["routine"]
  actions_enabled   = var.cloudwatch_alarms_enabled
  dso_topic_arn     = var.dso_topic_arn

  tags = var.tags
}

resource "aws_instance" "s_emts03_dat1_w" {
  ami           = "ami-0d16ebbf0d8306d63"
  instance_type = "m5.large"
  tags = {
    "AWSApplicationMigrationServiceManaged"        = "mgn.amazonaws.com"
    "AWSApplicationMigrationServiceSourceServerID" = "s-3b0fbaba80b4589b8"
    "Name"                                         = "s-emts03-dat1-w"
    "map-migrated"                                 = "mig5T578AWUOW"
    "mgn.amazonaws.com-job"                        = "mgnjob-341fafe1f230a87dd"
    "mgn.amazonaws.com-source-server"              = "s-3b0fbaba80b4589b8"
    "pbs:billing:environment"                      = "Dev"
    "pbs:billing:owner"                            = "Poonam-Singh"
    "pbs:billing:product"                          = "Ready-API"
  }
  tags_all = {
    "AWSApplicationMigrationServiceManaged"        = "mgn.amazonaws.com"
    "AWSApplicationMigrationServiceSourceServerID" = "s-3b0fbaba80b4589b8"
    "Name"                                         = "s-emts03-dat1-w"
    "map-migrated"                                 = "mig5T578AWUOW"
    "mgn.amazonaws.com-job"                        = "mgnjob-341fafe1f230a87dd"
    "mgn.amazonaws.com-source-server"              = "s-3b0fbaba80b4589b8"
    "pbs:billing:environment"                      = "Dev"
    "pbs:billing:owner"                            = "Poonam-Singh"
    "pbs:billing:product"                          = "Ready-API"
  }
}

import {
  to = aws_instance.s_emts03_dat1_w
  id = "i-04cf9c488ce8c1a1e"
}

module "emts03_alarms" {
  source = "../../modules/instance-alarms"

  environment   = "dev"
  instance_name = "emts03"
  instance_id   = aws_instance.s_emts03_dat1_w.id
  image_id      = aws_instance.s_emts03_dat1_w.ami
  instance_type = aws_instance.s_emts03_dat1_w.instance_type
  os_family     = "windows"
  disks         = [{ drive_letter = "C:" }]

  routine_topic_arn = module.cloudwatch_alerts.sns_topic_arns["routine"]
  actions_enabled   = var.cloudwatch_alarms_enabled
  dso_topic_arn     = var.dso_topic_arn

  tags = var.tags
}

resource "aws_instance" "s_emts02_dat1_w" {
  ami           = "ami-0d16ebbf0d8306d63"
  instance_type = "m5.xlarge"
  tags = {
    "AWSApplicationMigrationServiceManaged"        = "mgn.amazonaws.com"
    "AWSApplicationMigrationServiceSourceServerID" = "s-380f2ab3953df257f"
    "Name"                                         = "s-emts02-dat1-w"
    "map-migrated"                                 = "mig5T578AWUOW"
    "mgn.amazonaws.com-job"                        = "mgnjob-3445bec7fcedf243d"
    "mgn.amazonaws.com-source-server"              = "s-380f2ab3953df257f"
    "pbs:billing:environment"                      = "Dev"
    "pbs:billing:owner"                            = "Poonam-Singh"
    "pbs:billing:product"                          = "Ready-API"
  }
  tags_all = {
    "AWSApplicationMigrationServiceManaged"        = "mgn.amazonaws.com"
    "AWSApplicationMigrationServiceSourceServerID" = "s-380f2ab3953df257f"
    "Name"                                         = "s-emts02-dat1-w"
    "map-migrated"                                 = "mig5T578AWUOW"
    "mgn.amazonaws.com-job"                        = "mgnjob-3445bec7fcedf243d"
    "mgn.amazonaws.com-source-server"              = "s-380f2ab3953df257f"
    "pbs:billing:environment"                      = "Dev"
    "pbs:billing:owner"                            = "Poonam-Singh"
    "pbs:billing:product"                          = "Ready-API"
  }
}

import {
  to = aws_instance.s_emts02_dat1_w
  id = "i-0334e1242e1ceff4e"
}

module "emts02_alarms" {
  source = "../../modules/instance-alarms"

  environment   = "dev"
  instance_name = "emts02"
  instance_id   = aws_instance.s_emts02_dat1_w.id
  image_id      = aws_instance.s_emts02_dat1_w.ami
  instance_type = aws_instance.s_emts02_dat1_w.instance_type
  os_family     = "windows"
  disks         = [{ drive_letter = "C:" }]

  routine_topic_arn = module.cloudwatch_alerts.sns_topic_arns["routine"]
  actions_enabled   = var.cloudwatch_alarms_enabled
  dso_topic_arn     = var.dso_topic_arn

  tags = var.tags
}

resource "aws_security_group" "sbap01_sonarqube" {
  name_prefix = "sbap01-sonarqube-"
  description = "Dedicated SG for s-sbap01-dat1-x (SonarQube) application access"
  vpc_id      = "vpc-00f9a248160c17a5f"

  tags = merge(var.tags, { Name = "sbap01-sonarqube-sg" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "sbap01_sonarqube_9000" {
  security_group_id = aws_security_group.sbap01_sonarqube.id
  description       = "SonarQube web UI, on-prem"
  from_port         = 9000
  to_port           = 9000
  ip_protocol       = "tcp"
  cidr_ipv4         = "10.164.0.0/16"

  tags = merge(var.tags, { Name = "sbap01-sonarqube-9000" })
}

resource "aws_vpc_security_group_ingress_rule" "sbap01_sonarqube_9000_aws" {
  security_group_id = aws_security_group.sbap01_sonarqube.id
  description       = "SonarQube web UI, ghsd04 CI runner"
  from_port         = 9000
  to_port           = 9000
  ip_protocol       = "tcp"
  cidr_ipv4         = "10.202.0.0/16"

  tags = merge(var.tags, { Name = "sbap01-sonarqube-9000-aws" })
}

resource "aws_vpc_security_group_ingress_rule" "sbap01_sonarqube_22" {
  security_group_id = aws_security_group.sbap01_sonarqube.id
  description       = "SSH"
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
  cidr_ipv4         = "10.164.0.0/16"

  tags = merge(var.tags, { Name = "sbap01-sonarqube-22" })
}

resource "aws_vpc_security_group_ingress_rule" "sbap01_sonarqube_443" {
  security_group_id = aws_security_group.sbap01_sonarqube.id
  description       = "HTTPS"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  cidr_ipv4         = "10.164.0.0/16"

  tags = merge(var.tags, { Name = "sbap01-sonarqube-443" })
}

resource "aws_vpc_security_group_ingress_rule" "sbap01_sonarqube_3389" {
  security_group_id = aws_security_group.sbap01_sonarqube.id
  description       = "RDP"
  from_port         = 3389
  to_port           = 3389
  ip_protocol       = "tcp"
  cidr_ipv4         = "10.164.0.0/16"

  tags = merge(var.tags, { Name = "sbap01-sonarqube-3389" })
}

resource "aws_instance" "s_sbap01_dat1_x" {
  ami           = "ami-0447a785619664547"
  instance_type = "r5.large"
  vpc_security_group_ids = [
    aws_security_group.sbap01_sonarqube.id,
    "sg-01088e3be56d47a72",
  ]
  tags = {
    "AWSApplicationMigrationServiceManaged"        = "mgn.amazonaws.com"
    "AWSApplicationMigrationServiceSourceServerID" = "s-306129d7833208c43"
    "Name"                                         = "s-sbap01-dat1-x"
    "map-migrated"                                 = "mig5T578AWUOW"
    "mgn.amazonaws.com-job"                        = "mgnjob-39405a010ca796545"
    "mgn.amazonaws.com-source-server"              = "s-306129d7833208c43"
    "pbs:billing:environment"                      = "Dev"
    "pbs:billing:owner"                            = "Murali-Rajendran"
    "pbs:billing:product"                          = "SnoarQube"
  }
  tags_all = {
    "AWSApplicationMigrationServiceManaged"        = "mgn.amazonaws.com"
    "AWSApplicationMigrationServiceSourceServerID" = "s-306129d7833208c43"
    "Name"                                         = "s-sbap01-dat1-x"
    "map-migrated"                                 = "mig5T578AWUOW"
    "mgn.amazonaws.com-job"                        = "mgnjob-39405a010ca796545"
    "mgn.amazonaws.com-source-server"              = "s-306129d7833208c43"
    "pbs:billing:environment"                      = "Dev"
    "pbs:billing:owner"                            = "Murali-Rajendran"
    "pbs:billing:product"                          = "SnoarQube"
  }
}

import {
  to = aws_instance.s_sbap01_dat1_x
  id = "i-04bc18689d5d8a9c5"
}

module "config" {
  source = "../../modules/config"

  notification_topic_arn = module.cloudwatch_alerts.sns_topic_arns["routine"]
  enable_notifications   = true
  create_recorder        = false

  tags = var.tags
}

module "sbap01_alarms" {
  source = "../../modules/instance-alarms"

  environment   = "dev"
  instance_name = "sbap01"
  instance_id   = aws_instance.s_sbap01_dat1_x.id
  image_id      = aws_instance.s_sbap01_dat1_x.ami
  instance_type = aws_instance.s_sbap01_dat1_x.instance_type
  os_family     = "linux"
  disks = [
    { path = "/", device = "mapper/rhel-root", fstype = "xfs" },
    # sbap01 also has a real /home volume, separate from /.
    { label = "home", path = "/home", device = "mapper/rhel-home", fstype = "xfs" },
  ]
  services = [
    { name = "readyapi", pattern = "readyapi-testengine" },
    { name = "sonarqube", pattern = "/opt/sonarqube" },
    { name = "postgresql", pattern = "postgres" },
  ]

  routine_topic_arn = module.cloudwatch_alerts.sns_topic_arns["routine"]
  actions_enabled   = var.cloudwatch_alarms_enabled
  dso_topic_arn     = var.dso_topic_arn

  tags = var.tags
}