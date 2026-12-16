data "aws_caller_identity" "current" {}

data "aws_ssm_parameter" "active_app_version" {
  name = "/${var.project_prefix}/active-app-version"
}

locals {
  account_id            = data.aws_caller_identity.current.account_id
  app_version           = var.app_version != "" ? var.app_version : nonsensitive(data.aws_ssm_parameter.active_app_version.value)
  uploads_bucket_name   = "${var.project_prefix}-uploads-${local.account_id}"
  artifacts_bucket_name = "${var.project_prefix}-artifacts-${local.account_id}"
  ddb_table_name        = "${var.project_prefix}-files"
}
