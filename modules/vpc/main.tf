locals {
  name_prefix  = "${var.project_name}-${terraform.workspace}"
  azs          = ["${var.region}a", "${var.region}b", "${var.region}c"]
  cluster_name = "${local.name_prefix}-eks"
}

# ─── VPC ──────────────────────────────────────────────────────────────────────

resource "aws_vpc" "vpc_creation" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${local.name_prefix}-vpc"
  }
}

# ─── Internet Gateway ─────────────────────────────────────────────────────────

resource "aws_internet_gateway" "igw_creation" {
  vpc_id = aws_vpc.vpc_creation.id

  tags = {
    Name = "${local.name_prefix}-igw"
  }
}

# ─── Public Subnets ───────────────────────────────────────────────────────────

resource "aws_subnet" "public_subnets" {
  count = length(var.public_subnet_cidrs)

  vpc_id                  = aws_vpc.vpc_creation.id
  cidr_block              = var.public_subnet_cidrs[count.index]
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name                                          = "${local.name_prefix}-public-${count.index + 1}"
    Tier                                          = "public"
    "kubernetes.io/role/elb"                      = "1"
    "kubernetes.io/cluster/${local.cluster_name}" = "shared"
  }
}

# ─── Private Subnets ──────────────────────────────────────────────────────────

resource "aws_subnet" "private_subnets" {
  count = length(var.private_subnet_cidrs)

  vpc_id            = aws_vpc.vpc_creation.id
  cidr_block        = var.private_subnet_cidrs[count.index]
  availability_zone = local.azs[count.index]

  tags = {
    Name                                          = "${local.name_prefix}-private-${count.index + 1}"
    Tier                                          = "private"
    "kubernetes.io/role/internal-elb"             = "1"
    "kubernetes.io/cluster/${local.cluster_name}" = "shared"
  }
}

# ─── NAT Gateway (single — cost-conscious, one per env not one per AZ) ────────

resource "aws_eip" "nat_eip" {
  domain     = "vpc"
  depends_on = [aws_internet_gateway.igw_creation]

  tags = {
    Name = "${local.name_prefix}-nat-eip"
  }
}

resource "aws_nat_gateway" "nat_gw" {
  allocation_id = aws_eip.nat_eip.id
  subnet_id     = aws_subnet.public_subnets[0].id

  depends_on = [aws_internet_gateway.igw_creation]

  tags = {
    Name = "${local.name_prefix}-nat"
  }
}

# ─── Default Route Table (auto-created by AWS with every VPC, cannot be deleted)
# Managed here only to give it a name — no routes, no subnet associations.

resource "aws_default_route_table" "default_rt" {
  default_route_table_id = aws_vpc.vpc_creation.default_route_table_id

  tags = {
    Name = "${local.name_prefix}-rt-default"
  }
}

# ─── Route Tables ─────────────────────────────────────────────────────────────

resource "aws_route_table" "public_route_table" {
  vpc_id = aws_vpc.vpc_creation.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw_creation.id
  }

  tags = {
    Name = "${local.name_prefix}-rt-public"
  }
}

resource "aws_route_table" "private_route_table" {
  vpc_id = aws_vpc.vpc_creation.id

  tags = {
    Name = "${local.name_prefix}-rt-private"
  }
}

# Separate resource so the route is only added after the NAT gateway is fully ready.
# Inline route blocks race with NAT gateway creation and cause apply failures.
resource "aws_route" "private_nat_route" {
  route_table_id         = aws_route_table.private_route_table.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.nat_gw.id

  depends_on = [aws_nat_gateway.nat_gw]
}

# ─── Route Table Associations ─────────────────────────────────────────────────

resource "aws_route_table_association" "public_rt_assoc" {
  count = length(var.public_subnet_cidrs)

  subnet_id      = aws_subnet.public_subnets[count.index].id
  route_table_id = aws_route_table.public_route_table.id
}

resource "aws_route_table_association" "private_rt_assoc" {
  count = length(var.private_subnet_cidrs)

  subnet_id      = aws_subnet.private_subnets[count.index].id
  route_table_id = aws_route_table.private_route_table.id
}
