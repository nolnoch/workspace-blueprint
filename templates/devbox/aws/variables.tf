variable "name" {
  description = "Prefix for every named resource (security group, roles, SSM document, alarms, DLM role, systemd units on the box). Unique per box in the account."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,40}$", var.name))
    error_message = "name: lowercase letters, digits and hyphens, 2-41 characters, starting with a letter."
  }
}

# ---------------------------------------------------------------------------
# Network hook: attach to an existing subnet, or create a small VPC.
# ---------------------------------------------------------------------------

variable "network" {
  description = <<-EOT
    Exactly one of:
      subnet_id: attach the box to this existing subnet. It needs outbound internet (a NAT route,
        or an internet gateway route plus public_ip = true) for packages, git, the model API and the
        SSM agent.
      create: make a one-AZ VPC for the box. egress = "public_ip" puts the box in a public subnet with
        a public IPv4 address and no inbound rules (cheapest); egress = "nat" puts it in a private subnet
        behind a NAT gateway (no public address on the box; costs a NAT gateway).
    public_ip applies only with subnet_id.
  EOT
  type = object({
    subnet_id = optional(string)
    public_ip = optional(bool, false)
    create = optional(object({
      cidr_block        = string
      egress            = string
      availability_zone = optional(string)
    }))
  })

  validation {
    condition     = (var.network.subnet_id == null) != (var.network.create == null)
    error_message = "network: set exactly one of subnet_id or create."
  }

  validation {
    condition     = var.network.create == null || contains(["public_ip", "nat"], try(var.network.create.egress, ""))
    error_message = "network.create.egress must be \"public_ip\" or \"nat\"."
  }

  validation {
    condition     = var.network.create == null || can(cidrnetmask(try(var.network.create.cidr_block, "")))
    error_message = "network.create.cidr_block must be an IPv4 CIDR, e.g. 10.42.0.0/24."
  }
}

# ---------------------------------------------------------------------------
# Instance
# ---------------------------------------------------------------------------

variable "instance_type" {
  description = "EC2 instance type. See the Host section of BLUEPRINT.md for sizing; the architecture must match var.architecture."
  type        = string
}

variable "architecture" {
  description = "amd64 or arm64; picks the Ubuntu AMI. arm64 types (m8g and the like) cost less but some container images and tools ship amd64 only."
  type        = string
  default     = "amd64"

  validation {
    condition     = contains(["amd64", "arm64"], var.architecture)
    error_message = "architecture must be amd64 or arm64."
  }
}

variable "ubuntu_release" {
  description = "Ubuntu release whose current AMI Canonical publishes in SSM (/aws/service/canonical/ubuntu/server/<release>/...). Read at plan time; the instance ignores later AMI changes."
  type        = string
  default     = "26.04"
}

variable "root_volume_gb" {
  description = "Root gp3 volume size. It holds the workspace, every lane worktree and container images."
  type        = number
  default     = 150
}

variable "termination_protection" {
  description = "Set disable_api_termination. The root volume is the workspace; keep this on."
  type        = bool
  default     = true
}

variable "ssh_public_keys" {
  description = "Public keys installed for the AMI's default user on first boot (cloud-init). Empty = no SSH; Session Manager shells still work. SSH, when used, is tunnelled through Session Manager, never an open port."
  type        = list(string)
  default     = []
}

# ---------------------------------------------------------------------------
# Lane role hook: what lanes on the box may do in AWS.
# ---------------------------------------------------------------------------

variable "lane_role_name" {
  description = "Name of the role lanes assume. Default <name>-lane."
  type        = string
  default     = null
}

variable "lane_policy_json" {
  description = "IAM policy document (JSON) attached inline to the lane role: the org's list of reads lanes need. null = no inline policy. Required on purpose: decide it with the human (BLUEPRINT.md Host must-asks)."
  type        = string
}

variable "lane_managed_policy_arns" {
  description = "Managed policies attached to the lane role, e.g. arn:aws:iam::aws:policy/job-function/ViewOnlyAccess for metadata reads across services."
  type        = list(string)
  default     = []
}

# ---------------------------------------------------------------------------
# Idle stop, alerts, snapshots
# ---------------------------------------------------------------------------

variable "idle_stop" {
  description = "Stop the instance once it has had no Session Manager or SSH session, and no 5-minute CPU average at or above cpu_busy_percent, for after_minutes (and has been up that long). null = never stop on idle."
  type = object({
    after_minutes    = optional(number, 120)
    cpu_busy_percent = optional(number, 2)
  })
  default = {}
}

variable "metric_namespace" {
  description = "CloudWatch namespace for the idle publisher's metrics."
  type        = string
  default     = "Devbox"
}

variable "alarm_sns_topic_arn" {
  description = "SNS topic told when the box is running but its idle publisher has gone silent (idle stop is then off). null = the alarm exists with no action."
  type        = string
  default     = null
}

variable "snapshots" {
  description = "Daily EBS snapshots by Data Lifecycle Manager. time is UTC HH:MM; pick an hour the box is usually stopped or idle. null = no snapshots."
  type = object({
    time        = optional(string, "09:00")
    retain_days = optional(number, 7)
  })
  default = {}
}

variable "tags" {
  description = "Tags added to every resource the module creates (on top of provider default_tags)."
  type        = map(string)
  default     = {}
}
