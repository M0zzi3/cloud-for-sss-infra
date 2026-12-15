output "aws_account_id" {
  description = "AWS Account ID"
  value       = local.account_id
}

output "tfstate_bucket_name" {
  description = "S3 bucket name for Terraform remote state"
  value       = aws_s3_bucket.tfstate.id
}

output "artifacts_bucket_name" {
  description = "S3 bucket name for versioned application artifacts"
  value       = aws_s3_bucket.artifacts.id
}

output "ssm_version_parameter_name" {
  description = "SSM Parameter storing the active application version"
  value       = aws_ssm_parameter.active_app_version.name
}

output "github_oidc_role_arn" {
  description = "IAM Role ARN to configure as AWS_ROLE_ARN in GitHub Actions"
  value       = aws_iam_role.github_deploy.arn
}

## Add backend.tf
