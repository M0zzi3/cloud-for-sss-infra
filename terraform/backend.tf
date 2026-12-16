# Partial S3 backend configuration — avoids hardcoding account-specific values in Git.
# Initialize locally with:  terraform init -backend-config=backend.hcl
# Initialize in CI with:    terraform init -backend-config="bucket=..." -backend-config="region=..."
terraform {
  backend "s3" {
    key          = "prod/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}
