# Idle stop. The box decides whether it is idle and CloudWatch stops it, so every stop is in
# CloudTrail and the alarm history. A timer on the box publishes <metric_namespace>/Idle each
# minute (idle/devbox-idle.py): 1 only after after_minutes with no Session Manager or SSH session,
# no 5-minute CPU average at or above cpu_busy_percent, and at least after_minutes of uptime.
# CPU alone can't tell an attached, working human from an empty box (both sit near 1%).
# A stopped instance bills only for EBS.

locals {
  idle_enabled    = var.idle_stop != null
  idle_unit       = "${var.name}-idle"
  idle_dimensions = { InstanceId = aws_instance.this.id }
}

data "aws_iam_policy_document" "idle_metrics" {
  count = local.idle_enabled ? 1 : 0

  statement {
    sid       = "PublishIdleMetrics"
    actions   = ["cloudwatch:PutMetricData"]
    resources = ["*"] # PutMetricData has no resource ARN; the namespace condition scopes it
    condition {
      test     = "StringEquals"
      variable = "cloudwatch:namespace"
      values   = [var.metric_namespace]
    }
  }
}

resource "aws_iam_role_policy" "idle_metrics" {
  count  = local.idle_enabled ? 1 : 0
  name   = "idle-metrics"
  role   = aws_iam_role.instance.id
  policy = data.aws_iam_policy_document.idle_metrics[0].json
}

# The publisher, its systemd units and their install script ride one SSM Command document. The
# association pins the document's latest version, so a change here re-runs it on the next apply,
# and its daily schedule repairs a box whose copy drifted. It runs only while the box is up.
resource "aws_ssm_document" "idle" {
  count           = local.idle_enabled ? 1 : 0
  name            = local.idle_unit
  document_type   = "Command"
  document_format = "JSON"
  tags            = var.tags
  content = jsonencode({
    schemaVersion = "2.2"
    description   = "Install the devbox idle publisher and its timer"
    mainSteps = [{
      action = "aws:runShellScript"
      name   = "installIdlePublisher"
      inputs = {
        timeoutSeconds = "600"
        runCommand = split("\n", templatefile("${path.module}/idle/install.sh.tftpl", {
          unit          = local.idle_unit
          publisher_b64 = filebase64("${path.module}/idle/devbox-idle.py")
          env_b64 = base64encode(templatefile("${path.module}/idle/devbox-idle.env.tftpl", {
            instance_id      = aws_instance.this.id
            region           = local.region
            namespace        = var.metric_namespace
            idle_after_secs  = var.idle_stop.after_minutes * 60
            cpu_busy_percent = var.idle_stop.cpu_busy_percent
          }))
          service_b64 = base64encode(templatefile("${path.module}/idle/devbox-idle.service.tftpl", {
            unit = local.idle_unit
          }))
          timer_b64 = base64encode(templatefile("${path.module}/idle/devbox-idle.timer.tftpl", {
            unit = local.idle_unit
          }))
        }))
      }
    }]
  })
}

resource "aws_ssm_association" "idle" {
  count               = local.idle_enabled ? 1 : 0
  association_name    = local.idle_unit
  name                = aws_ssm_document.idle[0].name
  document_version    = aws_ssm_document.idle[0].latest_version
  schedule_expression = "rate(1 day)"

  targets {
    key    = "InstanceIds"
    values = [aws_instance.this.id]
  }

  depends_on = [aws_iam_role_policy.idle_metrics]
}

# Missing data is not breaching: a stopped box, or a publisher that hasn't run yet, never stops
# anything. 3 of 5 minutes rides out one lost publish.
resource "aws_cloudwatch_metric_alarm" "idle_stop" {
  count               = local.idle_enabled ? 1 : 0
  alarm_name          = "${var.name}-idle-stop"
  alarm_description   = "Stops the devbox once its publisher reports Idle: no session and no busy CPU for ${var.idle_stop.after_minutes} min"
  namespace           = var.metric_namespace
  metric_name         = "Idle"
  dimensions          = local.idle_dimensions
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 5
  datapoints_to_alarm = 3
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = ["arn:${local.partition}:automate:${local.region}:ec2:stop"]
  tags                = var.tags
}

# A dead publisher can't stop the box; it just leaves it running. This alarm fires when the box is
# up (EC2 reports CPU) but no Idle datapoint arrived for 10 minutes. Gating on CPU keeps it quiet
# while the box is stopped.
resource "aws_cloudwatch_metric_alarm" "idle_publisher_silent" {
  count               = local.idle_enabled ? 1 : 0
  alarm_name          = "${var.name}-idle-publisher-silent"
  alarm_description   = "The devbox is running but its idle publisher sent no Idle datapoint, so idle stop is off. On the box: journalctl -u ${local.idle_unit}; aws ssm describe-association-executions --association-id <the ${local.idle_unit} association id>."
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = var.alarm_sns_topic_arn == null ? [] : [var.alarm_sns_topic_arn]
  ok_actions          = var.alarm_sns_topic_arn == null ? [] : [var.alarm_sns_topic_arn]
  tags                = var.tags

  metric_query {
    id          = "silent"
    expression  = "IF(FILL(running, 0) > 0 AND FILL(published, 0) == 0, 1, 0)"
    label       = "Running without Idle datapoints"
    return_data = true
  }

  metric_query {
    id = "running"
    metric {
      namespace   = "AWS/EC2"
      metric_name = "CPUUtilization"
      dimensions  = local.idle_dimensions
      stat        = "SampleCount"
      period      = 300
    }
  }

  metric_query {
    id = "published"
    metric {
      namespace   = var.metric_namespace
      metric_name = "Idle"
      dimensions  = local.idle_dimensions
      stat        = "SampleCount"
      period      = 300
    }
  }
}
