# Daily EBS snapshots of the instance by Data Lifecycle Manager. The target tag carries var.name,
# so two boxes in one account never share a policy.

data "aws_iam_policy_document" "dlm_assume" {
  count = var.snapshots == null ? 0 : 1

  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["dlm.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "dlm" {
  count              = var.snapshots == null ? 0 : 1
  name               = "${var.name}-dlm"
  assume_role_policy = data.aws_iam_policy_document.dlm_assume[0].json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "dlm" {
  count      = var.snapshots == null ? 0 : 1
  role       = aws_iam_role.dlm[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/service-role/AWSDataLifecycleManagerServiceRole"
}

resource "aws_dlm_lifecycle_policy" "this" {
  count              = var.snapshots == null ? 0 : 1
  description        = "${var.name} daily snapshots keep ${var.snapshots.retain_days}" # DLM allows only [0-9A-Za-z _-]
  execution_role_arn = aws_iam_role.dlm[0].arn
  state              = "ENABLED"
  tags               = var.tags

  # The ARN alone orders this after the role but not after its policy, so DLM could validate a
  # role with no permissions yet.
  depends_on = [aws_iam_role_policy_attachment.dlm]

  policy_details {
    resource_types = ["INSTANCE"]
    target_tags    = local.snapshot_tag

    schedule {
      name = "daily-keep-${var.snapshots.retain_days}"

      create_rule {
        interval      = 24
        interval_unit = "HOURS"
        times         = [var.snapshots.time]
      }

      retain_rule {
        count = var.snapshots.retain_days
      }

      # copy_tags carries the instance's tags (provider default_tags included) onto each snapshot.
      # Don't add tags_to_add that repeat a copied key: DLM puts the whole policy in ERROR
      # ("Tag (...) is already defined") and takes no snapshot.
      copy_tags = true
    }
  }
}
