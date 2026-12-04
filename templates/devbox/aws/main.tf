/**
 * Devbox: one EC2 instance that hosts a multi-lane Claude Code workspace.
 *
 * Access is Session Manager only: the security group has no ingress rules. SSH (editor remotes,
 * scp) tunnels through the AWS-StartSSHSession document from an ~/.ssh/config ProxyCommand
 * (output `ssh_config`), so every session is authenticated by the operator's AWS identity and
 * logged in CloudTrail. Output `operator_policy_json` is the least an operator needs to connect.
 *
 * Credentials: the instance role holds only what the host needs (SSM, publishing its idle metric)
 * and the right to assume the lane role. Lanes reach AWS as the lane role through an
 * ~/.aws/config profile (output `aws_config`), so CloudTrail names the lane role, never the
 * instance role or a person. The lane role's grants are the caller's (lane_policy_json,
 * lane_managed_policy_arns); grants on other systems (a Kubernetes access entry, a database
 * user) are made by the caller against output `lane_role_arn`.
 *
 * IMDS allows one hop, so a container on a bridge network cannot reach instance credentials and
 * therefore cannot become the lane role. Host processes and --network host containers still can.
 */

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  region         = data.aws_region.current.region
  partition      = data.aws_partition.current.partition
  account_id     = data.aws_caller_identity.current.account_id
  lane_role_name = coalesce(var.lane_role_name, "${var.name}-lane")
  snapshot_tag   = { Snapshot = "${var.name}-daily" }
}

data "aws_ssm_parameter" "ubuntu_ami" {
  name = "/aws/service/canonical/ubuntu/server/${var.ubuntu_release}/stable/current/${var.architecture}/hvm/ebs-gp3/ami-id"
}

# ---------------------------------------------------------------------------
# Instance role
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "instance" {
  name               = var.name
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "instance_ssm" {
  role       = aws_iam_role.instance.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "instance_assume_lane" {
  statement {
    sid       = "AssumeLaneRole"
    actions   = ["sts:AssumeRole"]
    resources = [aws_iam_role.lane.arn]
  }
}

resource "aws_iam_role_policy" "instance_assume_lane" {
  name   = "assume-lane"
  role   = aws_iam_role.instance.id
  policy = data.aws_iam_policy_document.instance_assume_lane.json
}

resource "aws_iam_instance_profile" "this" {
  name = var.name
  role = aws_iam_role.instance.name
  tags = var.tags
}

# ---------------------------------------------------------------------------
# Lane role
# ---------------------------------------------------------------------------

# Only the instance role may assume it. Instance credentials are role credentials, so this is
# role chaining: a session lasts at most 1 h and the AWS CLI and SDKs refresh it.
data "aws_iam_policy_document" "lane_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = [aws_iam_role.instance.arn]
    }
  }
}

resource "aws_iam_role" "lane" {
  name               = local.lane_role_name
  description        = "Lanes on the ${var.name} devbox; grants are the org's lane read policy."
  assume_role_policy = data.aws_iam_policy_document.lane_assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "lane_managed" {
  for_each   = toset(var.lane_managed_policy_arns)
  role       = aws_iam_role.lane.name
  policy_arn = each.value
}

resource "aws_iam_role_policy" "lane" {
  count  = var.lane_policy_json == null ? 0 : 1
  name   = "lane-reads"
  role   = aws_iam_role.lane.id
  policy = var.lane_policy_json
}

# ---------------------------------------------------------------------------
# Instance
# ---------------------------------------------------------------------------

resource "aws_instance" "this" {
  ami                                  = nonsensitive(data.aws_ssm_parameter.ubuntu_ami.value) # a public AMI id; keep it readable in plans
  instance_type                        = var.instance_type
  subnet_id                            = local.subnet_id
  vpc_security_group_ids               = [aws_security_group.this.id]
  iam_instance_profile                 = aws_iam_instance_profile.this.name
  associate_public_ip_address          = local.public_ip
  disable_api_termination              = var.termination_protection
  instance_initiated_shutdown_behavior = "stop" # `shutdown -h` on the box stops it; the volume stays

  # cloud-init installs the keys for the AMI's default user on first boot only. A change here
  # stops and starts the instance in place, so batch it with other instance edits.
  user_data = length(var.ssh_public_keys) == 0 ? null : "#cloud-config\n${yamlencode({ ssh_authorized_keys = var.ssh_public_keys })}"

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_gb
    encrypted   = true
  }

  tags = merge(var.tags, var.snapshots == null ? {} : local.snapshot_tag, { Name = var.name })

  lifecycle {
    # The root volume holds the workspace. Without this, Canonical's next AMI refresh would plan a
    # replacement and destroy it; OS updates happen on the box with apt.
    ignore_changes = [ami]
  }
}
