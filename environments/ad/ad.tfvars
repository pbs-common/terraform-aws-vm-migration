aws_region = "us-east-1"

# CloudWatch alerts: ad is PROD tier. Two channels: routine (email, disk at 8%
# free) and critical (email, Slack, PagerDuty, for ping/service down and disk at 4%/0%
# free). Slack webhook secret and PagerDuty key are both live, by name only.
cloudwatch_alerts_notification_channels = {
  routine = {
    email_subscriptions = ["winopsdl@pbs.org"]
  }
  critical = {
    email_subscriptions                   = ["winopsdl@pbs.org"]
    slack_webhook_secret_name             = "ad-cloudwatch-alerts-slack-webhook"
    pagerduty_integration_key_secret_name = "ad-cloudwatch-alerts-pagerduty-key"
  }
}

# Confirmed settled, nothing stuck in ALARM, before flipping this on.
cloudwatch_alarms_enabled = true

# Golden AMI: AD-DS/DNS installed, not promoted, sysprepped. Built manually.
golden_ami_id = "ami-038905f9eb15c1313"

private_subnet_name_prefix = "pbs-sharedtools-useast1-subnet-private"
dc1_availability_zone      = "us-east-1a"
dc2_availability_zone      = "us-east-1b"

instance_type    = "t3.large"
root_volume_size = 100

tags = {
  "map-migrated"            = "mig5T578AWUOW"
  "pbs:billing:environment" = "ad"
  "pbs:billing:product"     = "active-directory"
  "pbs:billing:owner"       = "infra"
  "repo"                    = "https://github.com/pbs-common/terraform-aws-vm-migration.git"
}

# One SG per prefix list. 20 AD ports x CIDRs must stay under the 100-rule
# quota: on_prem 2x20=40, aws_shared 4x20=80, azure 4x20=80.
ad_security_groups = {
  on_prem = {
    groups = {
      # soc + cchq
      on_prem = ["10.168.0.0/16", "10.68.0.0/16"]
    }
  }
  aws_shared = {
    groups = {
      # 10.202/16 = sharedtools (DCs' own VPC); 10.192/15 prod, 10.196/15 staging,
      # 10.200/15 devtest (shared VPCs from 493948371351, reach the DCs via TGW + FortiGate).
      aws_shared = ["10.202.0.0/16", "10.192.0.0/15", "10.196.0.0/15", "10.200.0.0/15"]
    }
  }
  azure = {
    groups = {
      # 10.164.0.0/16 and 10.64.0.0/16 are the old overflow/overflow2 CIDRs, azure too.
      azure = ["10.190.0.0/16", "10.191.0.0/16", "10.164.0.0/16", "10.64.0.0/16"]
    }
  }
}

key_name = null

dso_topic_arn = "arn:aws:sns:us-east-1:600417784090:email-to-dso"
