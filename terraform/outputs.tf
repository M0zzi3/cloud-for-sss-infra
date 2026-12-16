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

output "vpc_id" {
  description = "ID of the custom Multi-AZ VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "IDs of the two public subnets (ALB and NAT Gateway)"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs of the two private subnets (EC2 Auto Scaling Group)"
  value       = aws_subnet.private[*].id
}

output "nat_gateway_public_ip" {
  description = "Elastic IP address of the NAT Gateway"
  value       = aws_eip.nat.public_ip
}

output "s3_vpc_endpoint_id" {
  description = "ID of the S3 VPC Gateway Endpoint"
  value       = aws_vpc_endpoint.s3.id
}

output "dynamodb_vpc_endpoint_id" {
  description = "ID of the DynamoDB VPC Gateway Endpoint"
  value       = aws_vpc_endpoint.dynamodb.id
}

output "alb_security_group_id" {
  description = "Security Group ID for the public Application Load Balancer"
  value       = aws_security_group.alb.id
}

output "app_ec2_security_group_id" {
  description = "Security Group ID for private APP EC2 instances"
  value       = aws_security_group.app_ec2.id
}
