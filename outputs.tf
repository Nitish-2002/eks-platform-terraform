# Root outputs — surfaces module outputs needed by external systems (CI/CD, scripts, other teams).
# Added incrementally as each module is completed.

# ─── VPC ──────────────────────────────────────────────────────────────────────

output "vpc_id" {
  description = "ID of the VPC for the current workspace environment"
  value       = module.vpc.vpc_id
}

output "vpc_cidr" {
  description = "CIDR block of the VPC"
  value       = module.vpc.vpc_cidr
}

output "public_subnet_ids" {
  description = "IDs of the 3 public subnets"
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "IDs of the 3 private subnets"
  value       = module.vpc.private_subnet_ids
}

# ─── JUMPHOST ─────────────────────────────────────────────────────────────────
# output "jumphost_instance_id" — added after modules/jumphost/ is complete

# ─── EKS ──────────────────────────────────────────────────────────────────────
# output "cluster_name"     — added after modules/eks/ is complete
# output "cluster_endpoint" — added after modules/eks/ is complete

# ─── ECR ──────────────────────────────────────────────────────────────────────
# output "ecr_repo_urls" — added after modules/ecr/ is complete

# ─── RDS ──────────────────────────────────────────────────────────────────────
# output "rds_endpoint" — added after modules/rds/ is complete

# ─── ACM ──────────────────────────────────────────────────────────────────────
# output "acm_certificate_arn" — added after modules/acm/ is complete

# ─── CLOUDFRONT ───────────────────────────────────────────────────────────────
# output "cloudfront_domain_name" — added after modules/cloudfront/ is complete
