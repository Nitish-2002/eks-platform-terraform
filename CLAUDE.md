# CLAUDE.md — Terraform EKS Infrastructure

This file governs how Claude Code assists with this project. Read it before writing any Terraform.

---

## Project Identity

- **Project name variable**: `<PROJECT_NAME>` — replace with the actual name at init time (e.g. `acme`)
- **Region**: `ap-south-1` (Mumbai)
- **Naming convention**: `<project>-<env>-<resource>` (e.g. `acme-dev-eks`, `acme-prod-vpc`)
- **Workspaces**: `dev`, `qa`, `prod` — always use `terraform.workspace` to drive per-env config
- **Root Terraform path**: repo root (no `infra/` subfolder)

---

## Non-Negotiable Rules

### 0. No Hardcoding
- **Zero hardcoded values anywhere in `.tf` files.** Every value that varies by environment, client, or deployment must come from a variable.
- This includes: CIDR blocks, instance types, domain names, account IDs, AMI IDs, bucket names, passwords, cluster versions, desired/min/max counts, port numbers, and region.
- Never use workspace-keyed local maps (e.g. `vpc_cidr_map = { dev = "...", qa = "..." }`) inside modules to simulate per-env config — that is hardcoding. Per-env values must come from `.tfvars`.
- The only acceptable literals in resource blocks are structural constants (e.g. `"terraform"` for the `ManagedBy` tag, protocol strings like `"tcp"`, `"HTTPS"`, boolean flags like `true`/`false`).
- If you catch yourself typing a value that a different project or environment would need to change — it must be a variable.

### 00. Strict Modularity
- **Every logical component lives in its own module under `modules/`.** No resource blocks at root level — `main.tf` at root contains only `module {}` blocks and `data` sources that feed multiple modules.
- Each module is independently usable: its `variables.tf` fully describes its inputs, its `outputs.tf` fully describes what it exposes. No module reaches outside its own directory.
- Modules never call other modules. All cross-module wiring happens in root `main.tf` by passing outputs as variables.
- If a resource belongs to a module (e.g. an SG for RDS), it lives inside that module — not at root, not in a shared file.
- No "util" or "common" catch-all modules. If something is shared, it is a variable passed in.

### 1. Naming
- Every resource name follows `<project>-<env>-<resource>`. No exceptions.
- Use `local.name_prefix = "${var.project_name}-${terraform.workspace}"` in every module.
- Tags must include: `Project`, `Environment`, `Owner`, `ManagedBy = "terraform"`.

### 2. State & Backend
- Backend: S3 with native TF 1.10+ state locking (`use_lockfile = true`). No DynamoDB.
- One shared `backend.hcl`. Never hardcode bucket/key inside `.tf` files.
- State key pattern: `<project>/<workspace>/terraform.tfstate` — workspaces handle the prefix.
- Never run `terraform init` without `-backend-config=backend.hcl`.

### 3. Secrets & Sensitive Values
- All env-specific secrets live in `environments/dev.tfvars`, `qa.tfvars`, `prod.tfvars`.
- These files are **gitignored** — never commit them.
- Mark sensitive variables with `sensitive = true` in `variables.tf`.
- Never hardcode passwords, keys, or ARNs in `.tf` files.

### 4. Terraform Version & Providers
- Terraform `>= 1.10` (for S3 native locking).
- AWS provider `~> 5.0` — the only provider at root level.
- No kubernetes or helm providers in root `providers.tf` or `versions.tf`. Terraform manages AWS infrastructure only. Helm chart deployments (ALB controller, etc.) happen outside Terraform — via CI script or post-apply step.
- Lock versions in `versions.tf`. Never use `>= x.0` for providers without an upper bound.

### 5. Module Boundaries
- Every module is **self-contained**: defines its own SGs, IAM roles, and locals.
- Modules communicate only through **outputs → variables** at the root `main.tf` level.
- No module may read another module's state directly (no `terraform_remote_state` cross-module).
- Security group IDs flow: `jumphost` outputs `sg_id` → passed into `eks` and `rds` as variables.

### 6. Security Groups
- Defined **inside** each module, not at root.
- Jump Host SG: **zero inbound rules** (SSM only). Allow all outbound.
- RDS SG: allow from node group SG + jump host SG only. Nothing else.
- EKS node SG: allow from jump host SG for kubectl via SSM tunnel.
- ALB SG: allow 80/443 from `0.0.0.0/0` and `::/0`.
- No SG rule ever opens `0.0.0.0/0` on any port other than 80/443 on the ALB.

### 7. IAM & Auth
- EKS auth: **Access Entries API only** — no `aws-auth` ConfigMap, no IRSA, no OIDC.
- Pod-level AWS access: **EKS Pod Identity** for all workloads (EBS CSI, ALB controller, S3, RDS).
- EC2 IAM role for jump host: `AmazonSSMManagedInstanceCore` only. No SSH keys, no port 22.
- Never use `AdministratorAccess` or `*` actions in IAM policies.

### 8. EKS
- Kubernetes version: `1.35`.
- Endpoint: **private only** (`endpoint_public_access = false`).
- Node groups: managed, on-demand. No spot, no Fargate.
- Addons managed by Terraform: `vpc-cni`, `coredns`, `kube-proxy`, `aws-ebs-csi-driver`.
- ALB Controller is **not** managed by Terraform — installed via `helm install` post-apply (see README).
- Cluster logging: `api`, `audit`, `authenticator`, `controllerManager`, `scheduler`.

### 9. VPC
- New VPC per environment. No VPC sharing.
- CIDRs: `dev=10.0.0.0/16`, `qa=10.1.0.0/16`, `prod=10.2.0.0/16`.
- AZs: `ap-south-1a`, `ap-south-1b`, `ap-south-1c`.
- **Single NAT gateway** per env (cost-conscious). Not one per AZ.
- EKS subnet tags applied to private subnets for ALB controller auto-discovery.

### 10. RDS
- Engine: PostgreSQL only.
- Deployed in private subnets. Never public.
- `prod` only gets Multi-AZ. `dev` and `qa` are Single-AZ.
- Password supplied via `.tfvars` as a `sensitive` variable.

### 11. S3
- All buckets: versioning on, public access fully blocked, SSE-S3 encryption.
- No bucket policies that allow public reads.

### 12. ACM
- Domain name comes from `var.domain_name` — set per env in `.tfvars` (e.g. `domain_name = "example.com"`).
- Two SANs on every cert: wildcard `*.<var.domain_name>` and apex `<var.domain_name>`.
- Validation method: DNS. Route53 is **not used** — validation records must be created manually.
- No `aws_route53_record` resource anywhere in this project.

### 13. CloudFront
- HTTPS only. Minimum TLS: TLSv1.2.
- OAC (Origin Access Control) for all S3 origins. Never OAI.
- No logging to S3 unless explicitly requested.

---

## Code Style Rules

### Terraform Files
- `versions.tf` — `terraform {}` block with required_providers only.
- `providers.tf` — provider configs only.
- `variables.tf` — all input variables with descriptions and types.
- `outputs.tf` — all outputs with descriptions.
- `main.tf` — module calls and data sources only. No resource blocks at root.
- Modules live in `modules/<name>/` and contain their own `main.tf`, `variables.tf`, `outputs.tf`.

### Variable Definitions
- Every variable must have a `description`.
- Every variable must have an explicit `type`.
- Use `default = null` only when the variable is truly optional.
- Sensitive variables: always add `sensitive = true`.

### Locals
- Use `locals {}` to avoid repetition. Prefer `local.name_prefix` over inline string interpolation.
- Per-env maps (instance type, size, etc.) must use `lookup(local.env_config[terraform.workspace], "key")` or a local map keyed by workspace.

### AWS Field Encoding
- Use plain ASCII only in all AWS resource `description`, `name`, and `tags` fields.
- Never use em dashes `—`, curly quotes `"` `"`, ellipsis `…`, or any non-ASCII character in values passed to AWS APIs. AWS rejects them with `InvalidParameterValue`.
- Use a plain hyphen `-` instead of an em dash, and straight quotes `"` instead of curly quotes.

### Resource Naming
- Never use `"this"` or `"main"` as a resource identifier — they are meaningless.
- Every resource identifier must describe its purpose or role:
  - `aws_vpc.vpc_creation`
  - `aws_internet_gateway.igw_creation`
  - `aws_nat_gateway.nat_gw`
  - `aws_eip.nat_eip`
  - `aws_route_table.public_route_table` / `private_route_table`
  - `aws_route_table_association.public_rt_assoc` / `private_rt_assoc`
  - `aws_subnet.public_subnets` / `private_subnets`
- Pattern: `<resource_short_name>_<purpose>` or `<adjective>_<resource_type>`. Apply consistently across all modules.
- Use underscores in resource identifiers, never hyphens.
- Tag every resource with at minimum a `Name` tag — standard tags (Project, Environment, Owner, ManagedBy) come from provider `default_tags`.

### No Inline Policies
- Always use `aws_iam_policy` + `aws_iam_role_policy_attachment`, not inline `aws_iam_role_policy`.

### Outputs
- Every module must output at minimum: its primary resource ID, ARN, and any SG IDs.
- Root `outputs.tf` surfaces module outputs needed by other systems (e.g., cluster name, ECR URLs).

---

## File Generation Order

When generating files for the first time, always follow this order:

1. `versions.tf` + `providers.tf`
2. `backend.hcl` + `environments/*.tfvars`
3. `variables.tf` + `outputs.tf` (root)
4. `modules/vpc/`
5. `modules/jumphost/`
6. `modules/eks/`
7. `modules/ecr/`
8. `modules/rds/`
9. `modules/s3/`
10. `modules/acm/`
11. `modules/cloudfront/`
12. `main.tf` (root)

Do not skip steps or reorder. Root `main.tf` is always last because it depends on knowing every module's interface.

---

## What Claude Must NOT Do

- Do not hardcode any value that varies by environment, client, or deployment — it must be a variable.
- Do not put resource blocks in root `main.tf` — every resource lives inside a module.
- Do not let one module call another module — all wiring is done at root only.
- Do not use `count` to differentiate environments — use `terraform.workspace` with local maps.
- Do not create `aws_route53_record` resources.
- Do not use IRSA or OIDC for pod IAM — use Pod Identity only.
- Do not create a DynamoDB table for state locking.
- Do not open port 22 on any security group.
- Do not add kubernetes or helm providers to `providers.tf` or `versions.tf` — Terraform manages AWS resources only.
- Do not use `latest` or unversioned Helm chart references.
- Do not generate `.tfvars` files with real secrets — use placeholder values and comment the format.
- Do not create a separate ALB module — ALB is created by the ALB controller Ingress at deploy time.
- Do not use `terraform_remote_state` to read another workspace's outputs.
- Do not use `aws-auth` ConfigMap for EKS cluster access.
- Do not hardcode AMI IDs — always use a `data "aws_ami"` source.

---

## Workspace Behaviour (important for teams)

Workspaces are stored in S3 — not locally. When a teammate clones the repo and runs
`terraform init`, they can immediately see all workspaces via `terraform workspace list`.
The only local file is `.terraform/environment` (gitignored) which tracks which workspace
*that developer* currently has selected.

**Never run plan/apply without confirming your workspace first:**
```bash
terraform workspace show   # confirm you are on the right env before every apply
```
Running apply on the `default` workspace by mistake creates a surprise fourth environment.

## Workflow Commands

```bash
# ── First time setup (run once per machine) ───────────────────────────────────

terraform init -backend-config=backend.hcl

# ── Every subsequent session — always confirm workspace first ─────────────────

terraform workspace list           # see all envs (reads from S3)
terraform workspace select dev     # switch to dev (or qa / prod)
terraform workspace show           # double-check before applying

# ── Plan & Apply ──────────────────────────────────────────────────────────────

terraform plan   -var-file=environments/dev.tfvars
terraform apply  -var-file=environments/dev.tfvars

# ── Destroy (be careful) ──────────────────────────────────────────────────────

terraform destroy -var-file=environments/dev.tfvars
```

---

## Checklist Before Generating Any Terraform File

- [ ] Does every resource follow `<project>-<env>-<resource>` naming?
- [ ] Does every resource have all four standard tags?
- [ ] Are ALL values that vary by env/client coming from variables — zero hardcoded literals?
- [ ] Does every resource live inside a module (no resource blocks at root)?
- [ ] Are modules wired only at root `main.tf` (no module-calls-module)?
- [ ] Are secrets coming from `.tfvars` (never hardcoded)?
- [ ] Are SGs self-contained in their module?
- [ ] Is IAM using least-privilege (no `*` actions)?
- [ ] Is EKS using Pod Identity (not IRSA)?
- [ ] Is the backend referencing `backend.hcl` only?
- [ ] Is the module interface fully defined (variables.tf + outputs.tf)?
