terraform {
  backend "s3" {
    # All configuration supplied via: terraform init -backend-config=backend.hcl
    # Do not add any values here — keep this block empty so backend.hcl is the
    # single source of truth and can be shared across all workspaces.
  }
}
