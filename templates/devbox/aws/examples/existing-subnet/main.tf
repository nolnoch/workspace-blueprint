# A devbox attached to an existing private subnet (with a NAT route) beside a Kubernetes cluster
# the lanes administer. Grants on systems outside IAM (the cluster access entry, the API security
# group rule) live here in the calling root, keyed on the module's outputs. Copy this directory,
# fill the locals, pick a state backend.

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75" # the current release when this example was written; look up the latest
    }
  }

  # backend "s3" {}
}

locals {
  region       = "us-east-1"
  name         = "devbox-sam" # one box per person: every named resource derives from this
  subnet_id    = "subnet-0123456789abcdef0"
  cluster_name = "dev-cluster"
}

provider "aws" {
  region = local.region

  default_tags {
    tags = { ManagedBy = "terraform", Component = local.name }
  }
}

data "aws_caller_identity" "current" {}

data "aws_eks_cluster" "dev" {
  name = local.cluster_name
}

# Each statement is a read the lanes need, scoped to named resources where the service allows.
data "aws_iam_policy_document" "lane" {
  statement {
    sid = "ReadClusterLogs"
    actions = [
      "logs:FilterLogEvents",
      "logs:GetLogEvents",
      "logs:DescribeLogStreams",
      "logs:StartQuery",
      "logs:GetQueryResults",
    ]
    resources = ["arn:aws:logs:${local.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/eks/${local.cluster_name}/cluster:*"]
  }

  statement {
    sid       = "DescribeCluster"
    actions   = ["eks:DescribeCluster"]
    resources = [data.aws_eks_cluster.dev.arn]
  }
}

module "devbox" {
  source = "../.."

  name          = local.name
  instance_type = "m8i.xlarge"
  network       = { subnet_id = local.subnet_id }

  ssh_public_keys          = ["ssh-ed25519 AAAA... sam@laptop"]
  lane_policy_json         = data.aws_iam_policy_document.lane.json
  lane_managed_policy_arns = ["arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"]
  alarm_sns_topic_arn      = null # an SNS topic that emails the operator, if the org has one
}

# The lanes administer the dev cluster: an access entry for the lane role.
resource "aws_eks_access_entry" "lane" {
  cluster_name  = data.aws_eks_cluster.dev.name
  principal_arn = module.devbox.lane_role_arn
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "lane_admin" {
  cluster_name  = data.aws_eks_cluster.dev.name
  principal_arn = aws_eks_access_entry.lane.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}

# A private cluster endpoint: let the box reach the API on 443.
resource "aws_vpc_security_group_ingress_rule" "cluster_api_from_devbox" {
  security_group_id            = data.aws_eks_cluster.dev.vpc_config[0].cluster_security_group_id
  description                  = "${local.name} to the cluster API"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = module.devbox.security_group_id
}

output "instance_id" { value = module.devbox.instance_id }
output "aws_config" { value = module.devbox.aws_config }
output "ssh_config" { value = module.devbox.ssh_config }
output "operator_policy_json" { value = module.devbox.operator_policy_json }
