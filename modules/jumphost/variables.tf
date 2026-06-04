variable "project_name" {
  description = "Project name used in resource naming: <project>-<env>-<resource>"
  type        = string
}

variable "vpc_id" {
  description = "ID of the VPC where the jump host will be deployed"
  type        = string
}

variable "public_subnet_id" {
  description = "ID of the public subnet to place the jump host in"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for the jump host"
  type        = string
  default     = "t3.medium"
}
