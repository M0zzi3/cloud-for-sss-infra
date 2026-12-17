# Cloud for SSS - Infrastructure Repository (`cloud-for-sss-infra`)

Declarative **Terraform**, keyless **Ansible over AWS SSM**, and automated **GitHub Actions (OIDC)** pipelines for a resilient, split-stack AWS file-sharing platform.

> **Strict Two-Repository Separation:** All application source code (`FastAPI`, `Mangum`, Jinja2 UI, and `pytest`/`moto` tests) lives exclusively in [`M0zzi3/cloud-for-sss-app`](https://github.com/M0zzi3/cloud-for-sss-app). This repository contains **pure infrastructure and configuration management only**-zero application source code, zero static AWS keys, and zero SSH keys.

---

## 1. System Architecture

The platform intentionally pairs **two distinct cloud architectures**-a **Serverless Upload API** and a **Multi-AZ Load-Balanced Compute Web APP**-sharing a private S3 storage bucket and an on-demand DynamoDB metadata table:

```mermaid
flowchart TB
    User["User / Client"]

    subgraph API_Tier["API Subsystem (Serverless - Ingestion)"]
        APIGW["Amazon API Gateway (HTTP API v2)"]
        Lambda["AWS Lambda (Python 3.12 + FastAPI/Mangum)"]
    end

    subgraph Data_Tier["Shared Data & Release Layer"]
        S3Uploads["Private S3 Uploads Bucket (SSE-S3, TLS-Only, Block Public Access)"]
        DDB["Amazon DynamoDB (cloud-for-sss-files, PAY_PER_REQUEST + PITR)"]
        S3Artifacts["Versioned S3 Artifacts Bucket (releases/<version>/api.zip & app.tar.gz)"]
        SSM["AWS SSM Parameter Store (/cloud-for-sss/active-app-version)"]
    end

    subgraph VPC["Custom Multi-AZ VPC (10.0.0.0/16 - eu-west-3)"]
        subgraph PubSub["Public Subnets (eu-west-3a & eu-west-3b)"]
            ALB["Application Load Balancer (alb-sg: HTTP 80)"]
            NAT["Single NAT Gateway (public-subnet-a)"]
        end
        subgraph PrivSub["Private Subnets (eu-west-3a & eu-west-3b)"]
            ASG["Auto Scaling Group (min=2, desired=2, max=3, Ubuntu 24.04 t3.micro, IMDSv2)"]
            EC2["Nginx :80 -> Uvicorn :8000 (app-ec2-sg: port 80 from alb-sg only, zero SSH)"]
        end
        VPCE["Free VPC Gateway Endpoints (S3 & DynamoDB)"]
    end

    User -->|"POST /upload, GET /health"| APIGW --> Lambda
    Lambda -->|"PutObject / DeleteObject (rollback)"| S3Uploads
    Lambda -->|"PutItem"| DDB

    User -->|"GET /, GET /download/{file_id}"| ALB --> EC2
    ASG -.->|"manages"| EC2
    EC2 -->|"Scan / GetItem via Gateway Endpoint"| VPCE --> DDB
    EC2 -->|"Generate 5-min SigV4 Pre-Signed URL"| S3Uploads
    User -->|"302 Redirect -> Direct HTTPS Download"| S3Uploads
    EC2 -->|"SSM Agent / APT / PyPI"| NAT
    Lambda -.->|"Loads releases/<ver>/api.zip"| S3Artifacts
    EC2 -.->|"Ansible pulls releases/<ver>/app.tar.gz"| S3Artifacts
    EC2 -.->|"Reads active version"| SSM
```

---

## 2. Repository Structure

```text
cloud-for-sss-infra/
├── bootstrap/                        # One-time account setup ($0/mo permanent layer)
│   ├── versions.tf                   # Terraform >= 1.11, hashicorp/aws ~> 5.80
│   ├── variables.tf                  # aws_region, project_prefix, github_username, repo names
│   ├── storage.tf                    # S3 remote state bucket + versioned artifacts bucket
│   ├── ssm.tf                        # /cloud-for-sss/active-app-version pointer
│   ├── oidc.tf                       # GitHub OIDC provider + least-privilege deploy role
│   └── outputs.tf                    # Outputs to copy into GitHub Actions repo variables
├── terraform/                        # Disposable core infrastructure (remote S3 state + .tflock)
│   ├── backend.tf                    # Partial S3 backend (use_lockfile = true, zero hardcoded IDs)
│   ├── backend.hcl.example           # Template for local backend.hcl (gitignored)
│   ├── versions.tf, variables.tf     # Provider config, default tags, sizing & CIDR variables
│   ├── ssm.tf                        # Reads active app version from SSM dynamically
│   ├── storage.tf                    # Private uploads S3 bucket (force_destroy=true) + DynamoDB
│   ├── vpc.tf                        # Multi-AZ VPC, 1 NAT GW, free S3/DDB Gateway Endpoints
│   ├── security.tf                   # Chained SGs (alb-sg -> app-ec2-sg, zero SSH)
│   ├── iam.tf                        # Least-privilege Lambda role & EC2 instance profile
│   ├── api_serverless.tf             # API Gateway HTTP API v2 + Lambda (Python 3.12)
│   ├── app_compute.tf                # Internet-facing ALB, TG, IMDSv2 Launch Template, ASG
│   ├── outputs.tf                    # API URL, ALB DNS, VPC/SG/IAM/ASG identifiers
│   └── .trivyignore.yaml             # Documented Trivy exclusions for deliberate FinOps tradeoffs
├── ansible/                          # Keyless configuration management over AWS SSM
│   ├── ansible.cfg                   # Enables amazon.aws.aws_ec2 dynamic inventory
│   ├── requirements.yml              # amazon.aws collection (>= 9.0.0)
│   ├── inventory.aws_ec2.yml         # Dynamic tag discovery + amazon.aws.aws_ssm (zero hardcoded IDs)
│   ├── playbook.yml                  # Applies webapp role to role_app_server
│   └── roles/webapp/                 # Idempotent Nginx + Python venv + Uvicorn systemd role
└── .github/workflows/
    ├── infra-deploy.yml              # Pipeline 1: Validate gate -> Terraform apply -> SSM Ansible
    ├── drift-and-security.yml        # Pipeline 3: Docker worker -> Trivy + Drift -> GitHub Issues
    └── infra-destroy.yml             # FinOps: Manual teardown of terraform/ (keeps bootstrap/)
```

---

## 3. Architectural & Security Design Decisions

| Domain                              | Selected Design                                                                                 | Rationale                                                                                                                                                                                                                                                                  |
| :---------------------------------- | :---------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Workload Split (20% Robustness)** | **Serverless API** (API GW + Lambda) + **Compute APP** (Multi-AZ ALB + ASG + EC2)               | Directly fulfills the requirement to use two genuinely different architectures while giving Terraform and Ansible clean, non-overlapping responsibilities.                                                                                                                 |
| **Metadata Database**               | **Amazon DynamoDB** (`PAY_PER_REQUEST` + PITR + SSE)                                            | Zero VPC ENI cold-start penalties for Lambda, zero OS patching, automatic scaling, and `$0/hr` idle cost (vs. RDS hourly charges).                                                                                                                                         |
| **File Downloads**                  | **Private S3 + 5-min SigV4 Pre-Signed URLs**                                                    | Keeps Block All Public Access strictly enforced (`403` on direct S3 access) while offloading binary download bandwidth directly to S3.                                                                                                                                     |
| **Network Isolation & FinOps**      | **Multi-AZ VPC** (2 Public / 2 Private) + **1 NAT GW** + **Free S3/DDB Gateway Endpoints**      | Keeps EC2 completely off the public internet (zero public IPs) while routing S3/DynamoDB traffic through free Gateway Endpoints, saving ~$32/month vs. dual NAT Gateways.                                                                                                  |
| **IaC vs. Config Split (30% IaC)**  | **Terraform** (AWS resources + Serverless API) + **Ansible** (fresh EC2 OS/Nginx/Uvicorn setup) | Strict separation of concerns: `cloud-for-sss-infra` holds zero application code; Ansible configures fresh ASG VMs idempotently (`changed=0` on re-runs) using `amazon.aws.aws_ec2` dynamic discovery and keyless `amazon.aws.aws_ssm` (zero SSH keys, zero bastion host). |
| **Remote State & Locking**          | **Partial S3 Backend (`use_lockfile = true`)**                                                  | Uses Terraform 1.11+ GA native S3 `.tflock` conditional writes (no extra DynamoDB lock table) and keeps AWS account IDs out of Git via `backend.hcl.example` / dynamic CI `-backend-config`.                                                                               |
| **Cross-Repo Version Linking**      | **Versioned S3 Artifacts (`releases/<version>/`) + SSM Pointer**                                | Decouples `cloud-for-sss-infra` and `cloud-for-sss-app` with immutable `sha-<short-sha>` artifacts (`api.zip` & `app.tar.gz`) linked via `/cloud-for-sss/active-app-version`.                                                                                              |
| **CI/CD Auth (20% Security)**       | **GitHub Actions OIDC** (legacy + immutable `@*` `sub` claims)                                  | Zero static `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` in GitHub Secrets; trust policy locked strictly to `refs/heads/main` of the two project repositories.                                                                                                            |
| **Compute & Storage Hardening**     | **IMDSv2 Required, Encrypted GP3 EBS, SG Chaining, Locked Default SG, TLS-Only S3**             | Prevents SSRF credential theft, enforces encryption at rest and in transit, blocks all direct traffic to EC2 (only port 80 from `alb-sg`), and passes Trivy `HIGH,CRITICAL` scans.                                                                                         |
| **Disposable FinOps Layer**         | **`bootstrap/` permanent (`$0/mo`) vs. `terraform/` disposable**                                | Allows tearing down hourly resources (NAT GW `~$0.045/hr`, ALB `~$0.025/hr`, EC2) with one click via `infra-destroy.yml` (`force_destroy = true` on uploads bucket) while preserving state, artifacts, and OIDC.                                                           |

---

## 4. Fresh AWS Account - Prerequisites & Bring-Up Guide

### Prerequisites (Local Workstation)

- **Terraform** `>= 1.11.0` (remote state currently written with `1.17.3`; pinned to `1.17.3` in CI)
- **AWS CLI v2** configured with administrative credentials for initial bootstrap
- **Ansible** (`ansible-core`, `boto3`, `botocore`, `amazon.aws >= 9.0.0`) + **AWS Session Manager Plugin** (only needed if running Ansible locally; CI installs them automatically)
- **Repository visibility:** Keep `cloud-for-sss-infra` **public** so Pipeline 2 in `cloud-for-sss-app` can sparse-checkout `ansible/` with the default `GITHUB_TOKEN` (if making this repo private, pass a fine-grained read-only PAT via `token:` in `cloud-for-sss-app/.github/workflows/app-deploy.yml`).
- Recommended: **AWS Budgets** alerts (e.g., `$10 / $25 / $50`) to protect educational credits

### Variables & Settings You Must Change for a New AWS Account / GitHub Owner

| Location                                                                                             | Variable / Setting                                   | What to Set                                                                                                                                                                                 |
| :--------------------------------------------------------------------------------------------------- | :--------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `bootstrap/terraform.tfvars` _(create locally, gitignored)_                                          | `github_username`                                    | Your **exact-case** GitHub username or org (e.g., `"M0zzi3"` - AWS IAM OIDC `sub` matching is case-sensitive).                                                                              |
| `bootstrap/terraform.tfvars`                                                                         | `aws_region`                                         | Target AWS region (default: `"eu-west-3"`; dynamically propagated to Terraform, workflows, and `ansible/inventory.aws_ec2.yml`).                                                            |
| `bootstrap/terraform.tfvars` _(advanced)_                                                            | `project_prefix`, `infra_repo_name`, `app_repo_name` | Defaults to `cloud-for-sss` / `cloud-for-sss-{infra,app}`; if renaming `project_prefix`, also update tag/resource filters in `ansible/inventory.aws_ec2.yml` and `.github/workflows/*.yml`. |
| `terraform/backend.hcl` _(copy from `backend.hcl.example`, gitignored)_                              | `bucket`, `region`                                   | `tfstate_bucket_name` output from Step 1 (e.g., `cloud-for-sss-tfstate-<your-account-id>`) and your AWS region.                                                                             |
| **GitHub Actions Variables** _(both repos → Settings → Secrets and variables → Actions → Variables)_ | `AWS_REGION`                                         | Your AWS region (e.g., `eu-west-3`).                                                                                                                                                        |
| **GitHub Actions Variables** _(both repos)_                                                          | `AWS_ROLE_ARN`                                       | `github_oidc_role_arn` output from Step 1.                                                                                                                                                  |
| **GitHub Actions Variables** _(both repos)_                                                          | `ARTIFACTS_BUCKET`                                   | `artifacts_bucket_name` output from Step 1.                                                                                                                                                 |
| **GitHub Actions Variables** _(both repos)_                                                          | `SSM_VERSION_PARAM`                                  | `ssm_version_parameter_name` output from Step 1 (`/cloud-for-sss/active-app-version`).                                                                                                      |

### Step-by-Step Day-0 Deployment Order

Because infrastructure (`cloud-for-sss-infra`) and application code (`cloud-for-sss-app`) are strictly separated, **AWS Lambda requires the first `api.zip` artifact to exist in S3 before `terraform apply` creates the Lambda function**:

#### Step 1 - Run One-Time Account Bootstrap (`bootstrap/`)

```bash
cd bootstrap
cat <<'EOF' > terraform.tfvars
github_username = "<YourExactGitHubUsername>"
aws_region      = "eu-west-3"
EOF

terraform init
terraform apply
terraform output
```

Copy the outputs (`github_oidc_role_arn`, `artifacts_bucket_name`, `ssm_version_parameter_name`) into **GitHub Actions Repository Variables** in **both** `cloud-for-sss-infra` and `cloud-for-sss-app` (zero static AWS Secrets needed).

#### Step 2 - Publish the First Application Release (`cloud-for-sss-app`)

Trigger **Pipeline 2 (`app-deploy.yml`)** in `cloud-for-sss-app` (via `workflow_dispatch` or push to `main`).

- Pipeline 2 runs `pytest`, packages Linux Python 3.12 `api.zip` and `app.tar.gz`, uploads them to `s3://<artifacts-bucket>/releases/sha-<short-sha>/`, updates `/cloud-for-sss/active-app-version`, and cleanly skips live Lambda/EC2 updates on Day-0 when infrastructure does not exist yet.

#### Step 3 - Provision Core Infrastructure & Configure EC2 (`terraform/` + `ansible/`)

- **Automated (Recommended):** Trigger **Pipeline 1 (`infra-deploy.yml`)** on `main` in GitHub Actions (runs validation → `terraform apply` → waits for EC2 SSM Online → runs keyless Ansible).
- **Or locally:**

  ```bash
  cd terraform
  cp backend.hcl.example backend.hcl
  # Edit backend.hcl with your state bucket name & region
  terraform init -backend-config=backend.hcl
  terraform apply

  cd ../ansible
  ansible-galaxy collection install -r requirements.yml
  # On Linux:
  ansible-playbook -i inventory.aws_ec2.yml playbook.yml
  # On macOS (avoids Python 3.13 CoreFoundation fork() SIGSEGV):
  ansible-inventory -i inventory.aws_ec2.yml --list --yaml > /tmp/aws_ec2_inv.yml
  OBJC_DISABLE_INITIALIZE_FORK_SAFETY=YES ansible-playbook -i /tmp/aws_ec2_inv.yml playbook.yml
  rm -f /tmp/aws_ec2_inv.yml
  ```

---

## 5. CI/CD Pipelines & FinOps Operations

| Workflow                                | File                                       | Trigger                                                | Execution & Behavior                                                                                                                                                                                                                                                                                                                                                                                                                           |
| :-------------------------------------- | :----------------------------------------- | :----------------------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Pipeline 1 - Infra Deploy**           | `.github/workflows/infra-deploy.yml`       | `push` / `pull_request` to `main`, `workflow_dispatch` | **Gate:** `terraform fmt -check -recursive`, `terraform validate`, `ansible-playbook --syntax-check`. On `main`: OIDC auth → dynamic `-backend-config` → `terraform apply -auto-approve` → waits for EC2 SSM `PingStatus: Online` → runs keyless Ansible over SSM.                                                                                                                                                                             |
| **Pipeline 3 - Drift & Security Audit** | `.github/workflows/drift-and-security.yml` | Daily `cron: "0 6 * * *"`, `workflow_dispatch`         | Runs inside an ephemeral **`public.ecr.aws/ubuntu/ubuntu:24.04` Docker container worker** with Terraform `1.17.3`, Trivy `v0.77.0`, and AWS CLI v2. Executes `trivy config --severity HIGH,CRITICAL` (using documented `terraform/.trivyignore.yaml`) and `terraform plan -detailed-exitcode -lock=false` (`0` = clean, `2` = drift). Automatically opens/updates labeled **`security-alert`** or **`drift-alert`** GitHub Issues on findings. |
| **FinOps - Infra Destroy**              | `.github/workflows/infra-destroy.yml`      | `workflow_dispatch` (requires typing `destroy`)        | Tears down all disposable hourly resources in `terraform/` (`NAT GW`, `ALB`, `ASG` EC2s, etc.) while leaving `bootstrap/` intact at `$0/month`.                                                                                                                                                                                                                                                                                                |

### Documented Trivy Exclusions (`terraform/.trivyignore.yaml`)

Only 5 deliberate architectural/FinOps tradeoffs are excluded with rationale (`AVD-AWS-0053`/`0054`/`0107` for public HTTP ALB without a paid Route 53 domain/ACM cert, `AVD-AWS-0104` for private EC2 NAT egress to SSM/APT/PyPI, and `AVD-AWS-0132` for free SSE-S3 vs. paid KMS CMKs). All other `HIGH`/`CRITICAL` controls (IMDSv2, encrypted EBS, Block Public Access, TLS-only S3 policies, Security Group chaining, zero SSH, least-privilege IAM, ALB invalid header dropping, DynamoDB SSE/PITR) remain strictly enforced.
