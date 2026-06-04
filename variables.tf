variable "aws_profile" {
  description = "AWS CLI named profile to use for authentication"
  type        = string
}

variable "project_name" {
  description = "Project name used in all resource names and tags: <project>-<env>-<resource>"
  type        = string
}

variable "region" {
  description = "AWS region for all resources"
  type        = string
  default     = "ap-south-1"
}

variable "owner" {
  description = "Owning team or individual — applied as the Owner tag on every resource"
  type        = string
}

# ─── Jump Host ────────────────────────────────────────────────────────────────

variable "jumphost_instance_type" {
  description = "EC2 instance type for the jump host"
  type        = string
  default     = "t3.medium"
}

# ─── VPC ──────────────────────────────────────────────────────────────────────

variable "vpc_cidr" {
  description = "CIDR block for the VPC (e.g. 10.0.0.0/16)"
  type        = string
}

variable "public_subnet_cidrs" {
  description = "List of 3 CIDR blocks for public subnets — one per AZ"
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "List of 3 CIDR blocks for private subnets — one per AZ"
  type        = list(string)
}
