# Terraform EKS Infrastructure

Production-grade AWS infrastructure for EKS-based workloads, managed with Terraform. Covers networking, compute, container registry, databases, storage, TLS, and CDN — all environment-isolated via Terraform workspaces.

---

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [Prerequisites](#prerequisites)
- [Repository Layout](#repository-layout)
- [Environment Configuration](#environment-configuration)
- [Modules](#modules)
- [Security Design](#security-design)
- [Getting Started](#getting-started)
- [Day-2 Operations](#day-2-operations)
- [Conventions](#conventions)
- [What Is NOT Managed Here](#what-is-not-managed-here)

---

## Architecture Overview

```
Internet
   │
   ▼
CloudFront (HTTPS only, TLSv1.2+)
   │          │
   │          └── S3 bucket (static assets, OAC)
   │
   ▼
ALB (created dynamically by ALB Controller Ingress)
   │
   ▼
EKS Cluster (private endpoint)
   │        │
   │        └── Managed Node Groups (on-demand)
   │
   ├── RDS PostgreSQL (private subnets)
   └── ECR (image registry)

Jump Host (public subnet, SSM only)
   ├── kubectl → EKS (via SSM tunnel)
   └── psql   → RDS (via SSM tunnel)
```

**Three environments** — `dev`, `qa`, `prod` — each get a completely isolated VPC and all resources. Workspaces drive the separation; a single set of `.tf` files serves all three.

---

## Prerequisites

| Tool | Minimum version | Purpose |
|------|----------------|---------|
| Terraform | 1.10+ | S3 native state locking |
| AWS CLI | 2.x | Auth + SSM tunnels |
| kubectl | 1.35+ | Cluster interaction |
| helm | 3.x | ALB Controller install (post-apply, not part of terraform) |
| Session Manager Plugin | latest | SSM tunnels from local machine |

### AWS Permissions Required (for the operator running Terraform)

The IAM principal running `terraform apply` needs permissions to create/manage: VPC, EC2, EKS, ECR, RDS, S3, IAM, ACM, CloudFront, SSM, Secrets Manager. Use a dedicated CI/CD role in production.

### Pre-created Resources (outside Terraform)

These must exist before `terraform init`:

| Resource | Why manual |
|----------|-----------|
| S3 bucket for state | Chicken-and-egg: Terraform can't manage its own backend |
| ACM DNS validation records | No Route53 in this project — added manually in your DNS provider |

---

## Repository Layout

```
terraform-project/
├── CLAUDE.md                  ← Rules for Claude Code (this project's AI assistant)
├── README.md                  ← This file
├── backend.hcl                ← Shared S3 backend config (no secrets)
├── versions.tf                ← Terraform + provider version constraints
├── providers.tf               ← AWS provider config only
├── variables.tf               ← All root input variables
├── outputs.tf                 ← Root outputs (cluster name, ECR URLs, etc.)
├── main.tf                    ← Module wiring (no resource blocks here)
├── environments/
│   ├── dev.tfvars             ← Dev secrets + overrides  [GITIGNORED]
│   ├── qa.tfvars              ← QA secrets + overrides   [GITIGNORED]
│   └── prod.tfvars            ← Prod secrets + overrides [GITIGNORED]
└── modules/
    ├── vpc/                   ← VPC, subnets, IGW, NAT, route tables
    ├── jumphost/              ← EC2 jump host, SSM IAM, security group
    ├── eks/                   ← Cluster, node groups, addons, ALB Controller
    ├── ecr/                   ← ECR repos, scan-on-push, lifecycle policy
    ├── rds/                   ← PostgreSQL, subnet group, security group
    ├── s3/                    ← App buckets, encryption, versioning
    ├── acm/                   ← ACM wildcard certificate (DNS validation)
    └── cloudfront/            ← CloudFront distributions, OAC
```

Each module contains: `main.tf`, `variables.tf`, `outputs.tf`.

---

## Environment Configuration

### Naming Convention

Every resource follows: **`<project>-<env>-<resource>`**

Examples:
- `acme-dev-eks` — EKS cluster in dev
- `acme-prod-vpc` — VPC in prod
- `acme-qa-rds` — RDS instance in QA

### Environment Differences

| Parameter | dev | qa | prod |
|-----------|-----|----|------|
| VPC CIDR | 10.0.0.0/16 | 10.1.0.0/16 | 10.2.0.0/16 |
| EKS node type | t3.medium | t3.large | m5.xlarge |
| EKS min/desired/max | 1/2/3 | 1/2/3 | 2/3/6 |
| RDS instance | db.t3.micro | db.t3.micro | db.t3.medium |
| RDS Multi-AZ | No | No | Yes |

### `.tfvars` File Format

**These files are gitignored.** Create them locally before running Terraform. Use `.tfvars.example` files (committed) as templates.

```hcl
# environments/dev.tfvars
project_name    = "acme"
owner           = "platform-team"
rds_password    = "changeme-dev"        # use Secrets Manager in prod
ecr_repo_names  = ["api", "worker", "frontend"]
```

---

## Modules

### `vpc/`
Creates a full network stack per environment. Outputs subnet IDs and VPC ID consumed by all other modules.

- 3 AZs: `ap-south-1a/b/c`
- 3 public + 3 private subnets
- 1 NAT gateway (shared — cost conscious)
- EKS tags on private subnets for ALB controller auto-discovery

### `jumphost/`
Single EC2 instance for private cluster access. **No SSH.** Access only via AWS Systems Manager Session Manager.

- Ubuntu 24.04 (latest AMI via data source)
- `t3.medium`, placed in first public subnet
- IAM role: `AmazonSSMManagedInstanceCore`
- SG: no inbound rules, all outbound allowed
- Outputs: `sg_id` → passed to `eks/` and `rds/`

### `eks/`
EKS cluster and node groups — pure AWS resources only.

- K8s `1.35`, private endpoint only
- Auth: Access Entries API (not `aws-auth`)
- Pod IAM: EKS Pod Identity (not IRSA/OIDC)
- Addons: `vpc-cni`, `coredns`, `kube-proxy`, `aws-ebs-csi-driver`
- Logging: api, audit, authenticator, controllerManager, scheduler
- ALB Controller: installed separately via `helm install` after cluster is up (see Step 5)

### `ecr/`
One ECR repository per service name passed in via variable.

- Scan on push: enabled
- Lifecycle: keep last 10 images, expire untagged after 7 days

### `rds/`
PostgreSQL in private subnets.

- Password: sensitive variable from `.tfvars`
- SG: allow from EKS node group SG + jump host SG
- `prod` only: `multi_az = true`

### `s3/`
Application S3 buckets.

- Versioning: enabled
- Public access block: all four settings enabled
- Encryption: SSE-S3 (AES-256)

### `acm/`
TLS certificate covering both the wildcard and apex for a client-supplied domain.

- Domain set per env via `domain_name` in `.tfvars` (e.g. `domain_name = "example.com"`)
- SANs: `*.<domain_name>` (wildcard) + `<domain_name>` (apex)
- Validation: DNS (records created manually — no Route53)
- Certificate ARN exported for use in CloudFront

### `cloudfront/`
CloudFront distribution per environment.

- HTTPS only, TLSv1.2_2021 security policy
- S3 origins use OAC (Origin Access Control)
- ALB origins use HTTPS-only forwarding

---

## Security Design

### Access Paths

```
Developer laptop
  └── AWS SSM Session Manager
        ├── Port-forward 6443 → Jump Host → EKS API (kubectl)
        └── Port-forward 5432 → Jump Host → RDS (psql)
```

No bastion SSH. No public EKS endpoint. No public RDS. All access is brokered through SSM, which is auditable in CloudTrail.

### Security Group Flows

```
Internet → ALB SG (80/443)
ALB SG   → EKS Node SG
JumpHost SG → EKS Node SG (kubectl tunnel)
JumpHost SG → RDS SG (DB tunnel)
EKS Node SG → RDS SG
```

JumpHost SG has **zero inbound rules** — SSM works outbound-only.

### IAM Principles

- Jump host: `AmazonSSMManagedInstanceCore` only
- Pod IAM: EKS Pod Identity associations (no OIDC, no IRSA)
- All policies: least-privilege, no `*` actions
- EKS cluster access: Access Entries only

---

## Getting Started

### Step 1 — Create the state bucket (one-time, manual)

```bash
aws s3api create-bucket \
  --bucket acme-terraform-state \
  --region ap-south-1 \
  --create-bucket-configuration LocationConstraint=ap-south-1

aws s3api put-bucket-versioning \
  --bucket acme-terraform-state \
  --versioning-configuration Status=Enabled
```

### Step 2 — Create your `.tfvars` files

```bash
cp environments/dev.tfvars.example environments/dev.tfvars
# Edit dev.tfvars with real values
```

### Step 3 — Initialize Terraform

```bash
terraform init -backend-config=backend.hcl
```

### Step 4 — Select workspace and apply

```bash
# Dev
terraform workspace select dev
terraform plan  -var-file=environments/dev.tfvars
terraform apply -var-file=environments/dev.tfvars

# QA
terraform workspace select qa
terraform apply -var-file=environments/qa.tfvars

# Prod
terraform workspace select prod
terraform apply -var-file=environments/prod.tfvars
```

### Step 5 — Connect to the cluster

```bash
# Update kubeconfig
aws eks update-kubeconfig \
  --name acme-dev-eks \
  --region ap-south-1

# Start SSM tunnel (terminal 1)
aws ssm start-session \
  --target <jumphost-instance-id> \
  --document-name AWS-StartPortForwardingSessionToRemoteHost \
  --parameters '{"host":["<eks-api-endpoint>"],"portNumber":["443"],"localPortNumber":["6443"]}'

# Use kubectl via tunnel (terminal 2)
kubectl --server=https://127.0.0.1:6443 get nodes
```

### Step 6 — Install the ALB Controller (post-apply, one-time per env)

Terraform provisions the IAM role and EKS Pod Identity association for the ALB controller.
The Helm install runs once after the cluster is ready:

```bash
helm repo add eks https://aws.github.io/eks-charts
helm repo update

helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  --namespace kube-system \
  --set clusterName=<project>-<env>-eks \
  --set serviceAccount.create=true \
  --set serviceAccount.name=aws-load-balancer-controller \
  --set region=ap-south-1 \
  --set vpcId=<vpc-id>
```

---

## Day-2 Operations

### Adding a new ECR repository

Add the repo name to `ecr_repo_names` in the appropriate `.tfvars` file, then run `terraform apply`.

### Scaling node groups

Update `desired_size`, `min_size`, or `max_size` in the `.tfvars` file for the target environment. Node group updates are done in a rolling fashion by EKS.

### Rotating the RDS password

1. Update `rds_password` in the `.tfvars` file.
2. Run `terraform apply` — RDS will apply the new password without downtime.

### ACM Certificate renewal

ACM auto-renews certificates. If the wildcard domain's DNS validation record is still in place (it should be permanent), renewal is automatic.

### Destroying an environment

```bash
terraform workspace select dev
terraform destroy -var-file=environments/dev.tfvars
```

> **Warning**: This deletes all resources including RDS databases and S3 buckets. S3 buckets with versioning enabled and objects present will fail to destroy unless `force_destroy = true` is set.

---

## Conventions

| Convention | Value |
|-----------|-------|
| Naming | `<project>-<env>-<resource>` |
| Region | `ap-south-1` |
| Workspaces | `dev`, `qa`, `prod` |
| State backend | S3 native locking (TF 1.10+) |
| EKS auth | Access Entries API |
| Pod IAM | EKS Pod Identity |
| State locking | S3 native (no DynamoDB) |
| SSH access | Disabled everywhere — use SSM |

---

## What Is NOT Managed Here

| Item | Why |
|------|-----|
| Route53 / DNS records | Manual — no hosted zone in this account |
| ACM validation DNS records | Created manually in your DNS provider |
| S3 state bucket | Bootstrapped manually before `terraform init` |
| ALB Controller (Helm) | Installed post-apply via `helm install` — see Step 6 |
| Kubernetes workloads | Deployed separately via Helm/kubectl |
| Secrets (DB passwords, API keys) | Provided via gitignored `.tfvars` files |
| CI/CD pipelines | Managed outside this repo |
