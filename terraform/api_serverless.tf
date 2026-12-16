locals {
  is_bootstrap_version = local.app_version == "bootstrap"
  lambda_function_name = "${var.project_prefix}-api"
  api_artifact_s3_key  = "releases/${local.app_version}/api.zip"
}

# ==============================================================================
# 1. Fresh-Account Bootstrap Fallback Zip (Zero-Manual-Intervention Apply)
# ==============================================================================
data "archive_file" "api_bootstrap" {
  type        = "zip"
  output_path = "${path.module}/.build/api-bootstrap.zip"

  source {
    filename = "api/main.py"
    content  = <<-EOF
      import json
      import os


      def handler(event, context):
          http_ctx = event.get("requestContext", {}).get("http", {})
          method = http_ctx.get("method", "GET")
          path = event.get("rawPath", http_ctx.get("path", "/"))
          version = os.environ.get("APP_VERSION", "bootstrap")

          if method == "GET" and path == "/health":
              return {
                  "statusCode": 200,
                  "headers": {"content-type": "application/json"},
                  "body": json.dumps(
                      {
                          "status": "ok",
                          "service": "api",
                          "version": version,
                          "mode": "bootstrap",
                      }
                  ),
              }

          return {
              "statusCode": 503,
              "headers": {"content-type": "application/json"},
              "body": json.dumps(
                  {
                      "detail": "Bootstrap placeholder active. Deploy cloud-for-sss-app to enable uploads.",
                      "version": version,
                  }
              ),
          }
    EOF
  }
}

resource "aws_s3_object" "api_bootstrap" {
  count = local.is_bootstrap_version ? 1 : 0

  bucket = local.artifacts_bucket_name
  key    = "releases/bootstrap/api.zip"
  source = data.archive_file.api_bootstrap.output_path
  etag   = data.archive_file.api_bootstrap.output_md5
}

# ==============================================================================
# 2. CloudWatch Log Groups (7-Day Retention for FinOps)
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
# 3. Serverless Upload API Lambda Function (Python 3.12 + Mangum)
# ==============================================================================
resource "aws_lambda_function" "api" {
  function_name = local.lambda_function_name
  description   = "Serverless file upload API (FastAPI + Mangum -> S3 + DynamoDB)"
  role          = aws_iam_role.lambda_api.arn
  runtime       = "python3.12"
  handler       = "api.main.handler"
  timeout       = 30
  memory_size   = 256

  s3_bucket        = local.artifacts_bucket_name
  s3_key           = local.api_artifact_s3_key
  source_code_hash = local.is_bootstrap_version ? data.archive_file.api_bootstrap.output_base64sha256 : null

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

  depends_on = [
    aws_cloudwatch_log_group.api_lambda,
    aws_iam_role_policy.lambda_api,
    aws_s3_object.api_bootstrap,
  ]
}

# ==============================================================================
# 4. Amazon API Gateway HTTP API (v2)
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
