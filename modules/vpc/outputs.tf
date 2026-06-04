output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.vpc_creation.id
}

output "vpc_cidr" {
  description = "CIDR block of the VPC"
  value       = aws_vpc.vpc_creation.cidr_block
}

output "public_subnet_ids" {
  description = "IDs of the 3 public subnets (one per AZ)"
  value       = aws_subnet.public_subnets[*].id
}

output "private_subnet_ids" {
  description = "IDs of the 3 private subnets (one per AZ)"
  value       = aws_subnet.private_subnets[*].id
}

output "nat_gateway_id" {
  description = "ID of the single NAT gateway"
  value       = aws_nat_gateway.nat_gw.id
}
