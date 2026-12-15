resource "aws_ssm_parameter" "active_app_version" {
  name        = "/${var.project_prefix}/active-app-version"
  description = "Active release version tag linking cloud-sss-app artifacts to cloud-sss-infra"
  type        = "String"
  value       = "bootstrap"

  lifecycle {
    ignore_changes = [value]
  }
}