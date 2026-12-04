# Network hook. Attach mode reads the given subnet; create mode builds a one-AZ VPC. Either way the
# box gets a security group with no ingress rules: every way in is Session Manager.

locals {
  create_network = var.network.create != null
  egress         = local.create_network ? var.network.create.egress : null
  # The box's own public IPv4 address: only when it sits in a public subnet.
  public_ip = local.create_network ? local.egress == "public_ip" : var.network.public_ip
}

data "aws_subnet" "attach" {
  count = local.create_network ? 0 : 1
  id    = var.network.subnet_id
}

# Pick an AZ that offers the instance type, unless one was given.
data "aws_ec2_instance_type_offerings" "type_azs" {
  count         = local.create_network && try(var.network.create.availability_zone, null) == null ? 1 : 0
  location_type = "availability-zone"

  filter {
    name   = "instance-type"
    values = [var.instance_type]
  }
}

locals {
  az = !local.create_network ? null : coalesce(
    try(var.network.create.availability_zone, null),
    try(sort(data.aws_ec2_instance_type_offerings.type_azs[0].locations)[0], null),
  )
  # Create mode: the public subnet is the lower half of the CIDR, the private subnet (nat only) the upper.
  public_cidr  = local.create_network ? cidrsubnet(var.network.create.cidr_block, 1, 0) : null
  private_cidr = local.create_network ? cidrsubnet(var.network.create.cidr_block, 1, 1) : null
}

resource "aws_vpc" "this" {
  count                = local.create_network ? 1 : 0
  cidr_block           = var.network.create.cidr_block
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = merge(var.tags, { Name = var.name })
}

resource "aws_internet_gateway" "this" {
  count  = local.create_network ? 1 : 0
  vpc_id = aws_vpc.this[0].id
  tags   = merge(var.tags, { Name = var.name })
}

resource "aws_subnet" "public" {
  count             = local.create_network ? 1 : 0
  vpc_id            = aws_vpc.this[0].id
  cidr_block        = local.public_cidr
  availability_zone = local.az
  tags              = merge(var.tags, { Name = "${var.name}-public" })
}

resource "aws_route_table" "public" {
  count  = local.create_network ? 1 : 0
  vpc_id = aws_vpc.this[0].id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this[0].id
  }

  tags = merge(var.tags, { Name = "${var.name}-public" })
}

resource "aws_route_table_association" "public" {
  count          = local.create_network ? 1 : 0
  subnet_id      = aws_subnet.public[0].id
  route_table_id = aws_route_table.public[0].id
}

# egress = "nat": NAT gateway in the public subnet, the box in a private one.
resource "aws_eip" "nat" {
  count  = local.egress == "nat" ? 1 : 0
  domain = "vpc"
  tags   = merge(var.tags, { Name = "${var.name}-nat" })
}

resource "aws_nat_gateway" "this" {
  count         = local.egress == "nat" ? 1 : 0
  allocation_id = aws_eip.nat[0].id
  subnet_id     = aws_subnet.public[0].id
  tags          = merge(var.tags, { Name = var.name })

  depends_on = [aws_internet_gateway.this]
}

resource "aws_subnet" "private" {
  count             = local.egress == "nat" ? 1 : 0
  vpc_id            = aws_vpc.this[0].id
  cidr_block        = local.private_cidr
  availability_zone = local.az
  tags              = merge(var.tags, { Name = "${var.name}-private" })
}

resource "aws_route_table" "private" {
  count  = local.egress == "nat" ? 1 : 0
  vpc_id = aws_vpc.this[0].id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.this[0].id
  }

  tags = merge(var.tags, { Name = "${var.name}-private" })
}

resource "aws_route_table_association" "private" {
  count          = local.egress == "nat" ? 1 : 0
  subnet_id      = aws_subnet.private[0].id
  route_table_id = aws_route_table.private[0].id
}

locals {
  vpc_id = local.create_network ? aws_vpc.this[0].id : data.aws_subnet.attach[0].vpc_id
  subnet_id = (
    !local.create_network ? var.network.subnet_id :
    local.egress == "nat" ? aws_subnet.private[0].id : aws_subnet.public[0].id
  )
}

resource "aws_security_group" "this" {
  name        = var.name
  description = "Devbox: no ingress; SSM and SSH arrive over Session Manager"
  vpc_id      = local.vpc_id
  tags        = merge(var.tags, { Name = var.name })
}

# Terraform strips AWS's default allow-all egress from a managed security group, so it is declared:
# the box needs outbound internet for packages, git, the model API, the AWS APIs and the SSM agent.
resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.this.id
  description       = "All egress"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
