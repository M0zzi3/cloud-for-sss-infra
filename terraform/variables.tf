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

variable "app_instance_type" {
  description = "EC2 instance type for the private APP Auto Scaling Group"
  type        = string
  default     = "t3.micro"
}

variable "asg_min_size" {
  description = "Minimum number of EC2 instances in the Multi-AZ APP Auto Scaling Group"
  type        = number
  default     = 2
}

variable "asg_desired_capacity" {
  description = "Desired number of EC2 instances in the Multi-AZ APP Auto Scaling Group"
  type        = number
  default     = 2
}

variable "asg_max_size" {
  description = "Maximum number of EC2 instances in the Multi-AZ APP Auto Scaling Group"
  type        = number
  default     = 3
}

variable "asg_health_check_type" {
  description = "ASG health check type (EC2 until Ansible configures /health, or ELB for ALB-driven replacement)"
  type        = string
  default     = "EC2"

  validation {
    condition     = contains(["EC2", "ELB"], var.asg_health_check_type)
    error_message = "asg_health_check_type must be either \"EC2\" or \"ELB\"."
  }
}

variable "asg_cpu_target_value" {
  description = "Average CPU utilization percentage target for ASG target-tracking scaling"
  type        = number
  default     = 60
}
