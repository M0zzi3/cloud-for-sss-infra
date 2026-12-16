locals {
  lambda_function_name = "${var.project_prefix}-api"
  api_artifact_s3_key  = "releases/${local.app_version}/api.zip"
}

# ==============================================================================
# 1. CloudWatch Log Groups (7-Day Retention for FinOps)
# ==============================================================================
resource "aws_cloudwatch_log_group" "api_lambda" {
  name              = "/aws/lambda/${local.lambda_function_name}"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_group" "api_gw" {
  name              = "/aws/apigateway/${var.project_prefix}-upload-api"
  retention_in_days = 7
}

# ==============================================================================
# 2. Serverless Upload API Lambda Function (Python 3.12 + Mangum)
# ==============================================================================
resource "aws_lambda_function" "api" {
  function_name = local.lambda_function_name
  description   = "Serverless file upload API (FastAPI + Mangum -> S3 + DynamoDB)"
  role          = aws_iam_role.lambda_api.arn
  runtime       = "python3.12"
  handler       = "api.main.handler"
  timeout       = 30
  memory_size   = 256

  s3_bucket = local.artifacts_bucket_name
  s3_key    = local.api_artifact_s3_key

  environment {
    variables = {
      UPLOADS_BUCKET = aws_s3_bucket.uploads.id
      DDB_TABLE      = aws_dynamodb_table.files.name
      APP_VERSION    = local.app_version
    }
  }

  tags = {
    AppVersion = local.app_version
  }

  # Pipeline 2 (cloud-for-sss-app) owns application code/version rollouts after initial provisioning.
  # Ignoring app-version fields prevents false-positive drift in Pipeline 3 while still detecting real infra drift.
  lifecycle {
    ignore_changes = [
      s3_key,
      environment[0].variables["APP_VERSION"],
      tags["AppVersion"],
      tags_all["AppVersion"],
    ]
  }

  depends_on = [
    aws_cloudwatch_log_group.api_lambda,
    aws_iam_role_policy.lambda_api,
  ]
}

# ==============================================================================
# 3. Amazon API Gateway HTTP API (v2)
# ==============================================================================
resource "aws_apigatewayv2_api" "http_api" {
  name          = "${var.project_prefix}-upload-api"
  description   = "Public HTTP API front-end for the Serverless Upload Lambda"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "lambda_api" {
  api_id                 = aws_apigatewayv2_api.http_api.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.api.invoke_arn
  integration_method     = "POST"
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "health" {
  api_id    = aws_apigatewayv2_api.http_api.id
  route_key = "GET /health"
  target    = "integrations/${aws_apigatewayv2_integration.lambda_api.id}"
}

resource "aws_apigatewayv2_route" "upload" {
  api_id    = aws_apigatewayv2_api.http_api.id
  route_key = "POST /upload"
  target    = "integrations/${aws_apigatewayv2_integration.lambda_api.id}"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.http_api.id
  name        = "$default"
  auto_deploy = true

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api_gw.arn
    format = jsonencode({
      requestId      = "$context.requestId"
      ip             = "$context.identity.sourceIp"
      requestTime    = "$context.requestTime"
      httpMethod     = "$context.httpMethod"
      routeKey       = "$context.routeKey"
      status         = "$context.status"
      protocol       = "$context.protocol"
      responseLength = "$context.responseLength"
    })
  }
}

resource "aws_lambda_permission" "api_gw" {
  statement_id  = "AllowExecutionFromAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http_api.execution_arn}/*/*"
}
