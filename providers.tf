provider "aws" {
  region  = var.region
  profile = var.aws_profile

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = terraform.workspace
      Owner       = var.owner
      ManagedBy   = "terraform"
    }
  }
}
