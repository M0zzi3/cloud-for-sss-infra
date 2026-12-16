variable "aws_region" {
  description = "AWS region where the project infrastructure is deployed"
  type        = string
  default     = "eu-west-3"
}

variable "project_prefix" {
  description = "Naming prefix shared across AWS resources and SSM parameters"
  type        = string
  default     = "cloud-for-sss"
}

variable "app_version" {
  description = "Optional application version override; when empty, reads /<project_prefix>/active-app-version from SSM"
  type        = string
  default     = ""
}

variable "infra_commit" {
  description = "Git commit SHA of the infrastructure repository applied to AWS (set by CI/CD)"
  type        = string
  default     = "local"
}

variable "enable_dynamodb_pitr" {
  description = "Enable Point-in-Time Recovery (PITR) on the DynamoDB metadata table"
  type        = bool
  default     = true
}

variable "uploads_cors_allowed_origins" {
  description = "Allowed CORS origins for GET/HEAD requests to the uploads S3 bucket"
  type        = list(string)
  default     = ["*"]
}

variable "vpc_cidr" {
  description = "CIDR block for the custom Multi-AZ VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for the two public subnets across two Availability Zones"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for the two private subnets across two Availability Zones"
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]
}
