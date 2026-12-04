output "instance_id" {
  value = aws_instance.this.id
}

output "region" {
  value = local.region
}

output "vpc_id" {
  value = local.vpc_id
}

output "subnet_id" {
  value = local.subnet_id
}

output "security_group_id" {
  description = "The box's security group. To let the box reach a private endpoint (a cluster API, a database), add an ingress rule on that endpoint's security group referencing this one."
  value       = aws_security_group.this.id
}

output "instance_role_arn" {
  value = aws_iam_role.instance.arn
}

output "lane_role_arn" {
  description = "The role lanes act as. Grant it access on other systems (e.g. a Kubernetes access entry) in the calling root."
  value       = aws_iam_role.lane.arn
}

output "lane_role_name" {
  value = aws_iam_role.lane.name
}

output "aws_config" {
  description = "Append to ~/.aws/config for the user lanes run as on the box, and export AWS_PROFILE=lane in that user's shell profile. Check: aws sts get-caller-identity shows the lane role."
  value       = <<-EOT
    [profile lane]
    role_arn = ${aws_iam_role.lane.arn}
    credential_source = Ec2InstanceMetadata
    region = ${local.region}
  EOT
}

output "ssh_config" {
  description = "Append to ~/.ssh/config on the operator's machine (needs the AWS CLI and the session-manager-plugin). Replace USER and the identity file. Only useful when ssh_public_keys is set."
  value       = <<-EOT
    Host ${var.name}
      HostName ${aws_instance.this.id}
      User USER
      IdentityFile ~/.ssh/id_ed25519
      ProxyCommand aws ssm start-session --region ${local.region} --target %h --document-name AWS-StartSSHSession --parameters portNumber=%p
  EOT
}

output "operator_policy_json" {
  description = "The least an operator needs to start, use and end sessions on this box. Attach it to the operator's IAM user, role or permission set; the module does not, because who operates the box is the org's call."
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "StartSessionOnThisBox"
        Effect = "Allow"
        Action = ["ssm:StartSession"]
        Resource = [
          aws_instance.this.arn,
          "arn:${local.partition}:ssm:${local.region}::document/AWS-StartSSHSession",
          "arn:${local.partition}:ssm:${local.region}:${local.account_id}:document/SSM-SessionManagerRunShell",
        ]
      },
      {
        Sid      = "EndOwnSessions"
        Effect   = "Allow"
        Action   = ["ssm:TerminateSession", "ssm:ResumeSession"]
        Resource = ["arn:${local.partition}:ssm:*:*:session/$${aws:userid}-*"]
      },
      {
        Sid      = "StartStopThisBox"
        Effect   = "Allow"
        Action   = ["ec2:StartInstances", "ec2:StopInstances"]
        Resource = [aws_instance.this.arn]
      },
      {
        Sid      = "SeeTheBox"
        Effect   = "Allow"
        Action   = ["ec2:DescribeInstances", "ssm:DescribeInstanceInformation", "ssm:DescribeSessions"]
        Resource = ["*"]
      },
    ]
  })
}
