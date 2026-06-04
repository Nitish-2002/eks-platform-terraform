variable "project_name" {
  description = "Project name used in resource naming: <project>-<env>-<resource>"
  type        = string
}

variable "region" {
  description = "AWS region — used to construct availability zone names"
  type        = string
}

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
