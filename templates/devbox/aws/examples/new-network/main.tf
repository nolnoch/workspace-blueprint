# A devbox in an account with no network to join: the module makes a one-AZ VPC, and the box gets
# a public IPv4 address with no inbound rules (egress = "nat" instead keeps it off the internet at
# the cost of a NAT gateway). Copy this directory, fill the locals, pick a state backend.

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75" # the current release when this example was written; look up the latest
    }
  }

  # Pick a backend with the human (BLUEPRINT.md Host must-asks). Local state is fine for one
  # operator; an S3 backend with use_lockfile = true for more than one.
  # backend "s3" {}
}

locals {
  region = "us-east-1"
  name   = "devbox"
}

provider "aws" {
  region = local.region

  default_tags {
    tags = { ManagedBy = "terraform", Component = local.name }
  }
}

# The lanes' AWS reads: start from what they demonstrably need and widen on evidence. This sample
# lets lanes read the box's own CloudWatch metrics and nothing else.
data "aws_iam_policy_document" "lane" {
  statement {
    sid       = "ReadMetrics"
    actions   = ["cloudwatch:GetMetricData", "cloudwatch:ListMetrics"]
    resources = ["*"]
  }
}

module "devbox" {
  source = "../.."

  name          = local.name
  instance_type = "m8i.2xlarge" # see BLUEPRINT.md Host sizing
  network = {
    create = { cidr_block = "10.42.0.0/24", egress = "public_ip" }
  }

  ssh_public_keys          = [] # add the operator's public key to use SSH over Session Manager
  lane_policy_json         = data.aws_iam_policy_document.lane.json
  lane_managed_policy_arns = []
}

output "instance_id" { value = module.devbox.instance_id }
output "aws_config" { value = module.devbox.aws_config }
output "ssh_config" { value = module.devbox.ssh_config }
output "operator_policy_json" { value = module.devbox.operator_policy_json }
