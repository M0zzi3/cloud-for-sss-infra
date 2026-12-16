# ==============================================================================
# 1. Serverless Upload API — Least-Privilege Lambda Execution Role
# ==============================================================================
data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    sid     = "AllowLambdaAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda_api" {
  name               = "${var.project_prefix}-lambda-api-role"
  description        = "Least-privilege execution role for the Serverless Upload API Lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

data "aws_iam_policy_document" "lambda_api_permissions" {
  statement {
    sid    = "UploadsS3WriteAndCompensate"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:DeleteObject"
    ]
    resources = [
      "${aws_s3_bucket.uploads.arn}/uploads/*"
    ]
  }

  statement {
    sid    = "FilesDynamoDBWrite"
    effect = "Allow"
    actions = [
      "dynamodb:PutItem"
    ]
    resources = [
      aws_dynamodb_table.files.arn
    ]
  }

  statement {
    sid    = "LambdaCloudWatchLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]
    resources = [
      "${aws_cloudwatch_log_group.api_lambda.arn}:*"
    ]
  }
}

resource "aws_iam_role_policy" "lambda_api" {
  name   = "${var.project_prefix}-lambda-api-policy"
  role   = aws_iam_role.lambda_api.id
  policy = data.aws_iam_policy_document.lambda_api_permissions.json
}

# ==============================================================================
# 2. Compute APP — Least-Privilege EC2 Role & Instance Profile (Keyless SSM)
# ==============================================================================
data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    sid     = "AllowEC2AssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2_app" {
  name               = "${var.project_prefix}-ec2-app-role"
  description        = "Least-privilege IAM role for private APP EC2 instances (SSM + S3 read + DynamoDB read)"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
}

data "aws_iam_policy_document" "ec2_app_permissions" {
  statement {
    sid    = "ReadUploadedFilesForPresigning"
    effect = "Allow"
    actions = [
      "s3:GetObject"
    ]
    resources = [
      "${aws_s3_bucket.uploads.arn}/uploads/*"
    ]
  }

  statement {
    sid    = "ReadAppReleaseArtifacts"
    effect = "Allow"
    actions = [
      "s3:GetObject"
    ]
    resources = [
      "arn:aws:s3:::${local.artifacts_bucket_name}/releases/*"
    ]
  }

  statement {
    sid    = "ReadFileMetadata"
    effect = "Allow"
    actions = [
      "dynamodb:Scan",
      "dynamodb:GetItem"
    ]
    resources = [
      aws_dynamodb_table.files.arn
    ]
  }

  statement {
    sid    = "ReadProjectSSMParameters"
    effect = "Allow"
    actions = [
      "ssm:GetParameter"
    ]
    resources = [
      "arn:aws:ssm:${var.aws_region}:${local.account_id}:parameter/${var.project_prefix}/*"
    ]
  }
}

resource "aws_iam_role_policy" "ec2_app" {
  name   = "${var.project_prefix}-ec2-app-policy"
  role   = aws_iam_role.ec2_app.id
  policy = data.aws_iam_policy_document.ec2_app_permissions.json
}

resource "aws_iam_role_policy_attachment" "ec2_ssm_core" {
  role       = aws_iam_role.ec2_app.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ec2_app" {
  name = "${var.project_prefix}-ec2-app-profile"
  role = aws_iam_role.ec2_app.name
}
