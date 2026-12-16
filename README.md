# Cloud for SSS - Infrastructure Repository (`cloud-for-sss-infra`)

Terraform and Ansible infrastructure-as-code for the split-stack AWS file-sharing platform. Application code lives exclusively in [`M0zzi3/cloud-for-sss-app`](https://github.com/M0zzi3/cloud-for-sss-app); this repository contains **infrastructure and configuration management only** (zero application source code).

---

## Fresh AWS Account - Initial Bring-Up Order (Day-0 Guide)

Because infrastructure (`cloud-for-sss-infra`) and application code (`cloud-for-sss-app`) are strictly separated into two repositories linked via S3 artifacts + SSM Parameter Store, **AWS Lambda requires the initial `api.zip` artifact to exist in S3 before `terraform apply` creates the Lambda function**. Follow this exact 3-step sequence on a brand-new AWS account:

### Step 1 - Run One-Time Account Bootstrap (`bootstrap/`)

Creates the Terraform remote state bucket (`cloud-for-sss-tfstate-<account-id>`), versioned artifacts bucket (`cloud-for-sss-artifacts-<account-id>`), SSM parameter `/cloud-for-sss/active-app-version`, and the GitHub Actions OIDC IAM role.

1. Create `bootstrap/terraform.tfvars` (gitignored) with your exact GitHub username casing and AWS region:
   ```hcl
   github_username = "M0zzi3"
   aws_region      = "eu-west-3"
   ```
2. Apply the bootstrap stack:
   ```bash
   cd bootstrap
   terraform init
   terraform apply
   ```
3. Configure the GitHub Actions repository variables in **both** repositories (`AWS_REGION`, `AWS_ROLE_ARN`, `ARTIFACTS_BUCKET`, `SSM_VERSION_PARAM`) using the outputs from `terraform output`.

### Step 2 - Publish the First Application Release (`cloud-for-sss-app`)

Publish the real `api.zip` (and `app.tar.gz`) from `cloud-for-sss-app` into the artifacts bucket and update the SSM version pointer so Terraform can deploy the real application artifact with zero placeholder code:

- **Via CI/CD (recommended):** Trigger **Pipeline 2 (`app-deploy.yml`)** in `cloud-for-sss-app`, which runs `pytest`, packages Linux Python 3.12 wheels into `releases/<version>/api.zip` and `app.tar.gz`, uploads them to S3, and updates `/cloud-for-sss/active-app-version`.
- **Or manually for the very first bring-up:**
  1. Build a Linux `x86_64` Python 3.12 Lambda zip from `cloud-for-sss-app/api/` and upload it to:
     ```
     s3://cloud-for-sss-artifacts-<account-id>/releases/<version>/api.zip
     ```
  2. Point SSM to that version:
     ```bash
     aws ssm put-parameter \
       --name "/cloud-for-sss/active-app-version" \
       --type "String" \
       --value "<version>" \
       --overwrite \
       --region eu-west-3
     ```

### Step 3 - Provision Core Infrastructure (`terraform/`)

1. Copy `terraform/backend.hcl.example` to `terraform/backend.hcl` (gitignored) and set your state bucket name (`cloud-for-sss-tfstate-<account-id>`) and region (`eu-west-3`).
2. Initialize and apply:
   ```bash
   cd terraform
   terraform init -backend-config=backend.hcl
   terraform apply
   ```
3. Once the EC2 Auto Scaling Group is running, configure the private EC2 instances via Ansible (`ansible/`).

---

> _Additional sections (architecture diagram, design decisions, Ansible runbook, and CI/CD pipeline guides) will be completed in Phase 6B._
