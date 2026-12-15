variable "aws_region" {
  description = "AWS region where the project infrastructure will be deployed"
  type        = string
  default     = "eu-west-3"
}

variable "project_prefix" {
  description = "Naming prefix for all AWS resources and SSM parameters"
  type        = string
  default     = "cloud-for-sss"
}

variable "github_username" {
  description = "GitHub username"
  type        = string
}

variable "app_repo_name" {
  description = "GitHub app repository"
  type        = string
  default     = "cloud-for-sss-app"
}

variable "infra_repo_name" {
  description = "GitHub infra repository"
  type        = string
  default     = "cloud-for-sss-infra"
}