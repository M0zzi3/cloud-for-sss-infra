output "aws_account_id" {
  description = "AWS Account ID"
  value       = local.account_id
}

output "active_app_version" {
  description = "Active application release version resolved from SSM or var.app_version"
  value       = local.app_version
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

output "api_endpoint_url" {
  description = "Public base URL of the API Gateway HTTP API"
  value       = aws_apigatewayv2_api.http_api.api_endpoint
}

output "lambda_function_name" {
  description = "Name of the Serverless Upload API Lambda function"
  value       = aws_lambda_function.api.function_name
}

output "lambda_role_arn" {
  description = "ARN of the least-privilege IAM execution role for the Upload API Lambda"
  value       = aws_iam_role.lambda_api.arn
}

output "ec2_instance_profile_name" {
  description = "Name of the IAM Instance Profile for private APP EC2 instances"
  value       = aws_iam_instance_profile.ec2_app.name
}

output "ec2_role_arn" {
  description = "ARN of the least-privilege IAM role for private APP EC2 instances"
  value       = aws_iam_role.ec2_app.arn
}

output "alb_dns_name" {
  description = "Public DNS name of the Application Load Balancer"
  value       = aws_lb.app.dns_name
}

output "alb_arn" {
  description = "ARN of the Application Load Balancer"
  value       = aws_lb.app.arn
}

output "target_group_arn" {
  description = "ARN of the ALB Target Group for APP EC2 instances"
  value       = aws_lb_target_group.app.arn
}

output "ubuntu_ami_id" {
  description = "Resolved Ubuntu 24.04 LTS AMI ID used by the Launch Template"
  value       = data.aws_ami.ubuntu.id
}

output "launch_template_id" {
  description = "ID of the hardened EC2 Launch Template for APP instances"
  value       = aws_launch_template.app.id
}

output "asg_name" {
  description = "Name of the Multi-AZ APP Auto Scaling Group"
  value       = aws_autoscaling_group.app.name
}
