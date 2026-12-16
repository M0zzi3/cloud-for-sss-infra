output "aws_account_id" {
  description = "AWS Account ID"
  value       = local.account_id
}

output "active_app_version" {
  description = "Active application release version resolved from SSM or var.app_version"
  value       = local.app_version
  sensitive   = true
}

output "uploads_bucket_name" {
  description = "Name of the private S3 bucket storing user-uploaded files"
  value       = aws_s3_bucket.uploads.id
}

output "uploads_bucket_arn" {
  description = "ARN of the private S3 bucket storing user-uploaded files"
  value       = aws_s3_bucket.uploads.arn
}

output "dynamodb_table_name" {
  description = "Name of the DynamoDB table storing uploaded file metadata"
  value       = aws_dynamodb_table.files.name
}

output "dynamodb_table_arn" {
  description = "ARN of the DynamoDB table storing uploaded file metadata"
  value       = aws_dynamodb_table.files.arn
}
