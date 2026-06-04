# Root module — wires all child modules together.
# No resource blocks here. Only module calls and data sources shared across modules.
# Each module block is added as the corresponding module is completed.

# ─── VPC ──────────────────────────────────────────────────────────────────────

module "vpc" {
  source = "./modules/vpc"

  project_name         = var.project_name
  region               = var.region
  vpc_cidr             = var.vpc_cidr
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
}

# ─── JUMPHOST ─────────────────────────────────────────────────────────────────

module "jumphost" {
  source = "./modules/jumphost"

  project_name     = var.project_name
  vpc_id           = module.vpc.vpc_id
  public_subnet_id = module.vpc.public_subnet_ids[0]
  instance_type    = var.jumphost_instance_type
}

# ─── EKS ──────────────────────────────────────────────────────────────────────
# Added after modules/eks/ is complete.

# ─── ECR ──────────────────────────────────────────────────────────────────────
# Added after modules/ecr/ is complete.

# ─── RDS ──────────────────────────────────────────────────────────────────────
# Added after modules/rds/ is complete.

# ─── S3 ───────────────────────────────────────────────────────────────────────
# Added after modules/s3/ is complete.

# ─── ACM ──────────────────────────────────────────────────────────────────────
# Added after modules/acm/ is complete.

# ─── CLOUDFRONT ───────────────────────────────────────────────────────────────
# Added after modules/cloudfront/ is complete.
