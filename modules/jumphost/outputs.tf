output "instance_id" {
  description = "ID of the jump host EC2 instance"
  value       = aws_instance.jumphost_instance.id
}

output "public_ip" {
  description = "Public IP of the jump host (for SSM target reference)"
  value       = aws_instance.jumphost_instance.public_ip
}

output "sg_id" {
  description = "Security group ID of the jump host — passed to EKS and RDS modules to allow tunnel access"
  value       = aws_security_group.jumphost_sg.id
}
