# ==============================================================================
# 1. GitHub Actions OIDC Identity Provider
# ==============================================================================
resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1", "1c58a3a8518e8759bf075b76b750d4f2df264fcd"]
}

# ==============================================================================
# 2. Trust Policy Scoped Strictly to main Branches of Both Project Repos
# ==============================================================================
data "aws_iam_policy_document" "github_oidc_trust" {
  statement {
    sid     = "AllowGitHubActionsMainBranches"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_username}/${var.infra_repo_name}:ref:refs/heads/main",
        "repo:${var.github_username}@*/${var.infra_repo_name}@*:ref:refs/heads/main",
        "repo:${var.github_username}/${var.app_repo_name}:ref:refs/heads/main",
        "repo:${var.github_username}@*/${var.app_repo_name}@*:ref:refs/heads/main"
      ]
    }
  }
}

resource "aws_iam_role" "github_deploy" {
  name               = "${var.project_prefix}-github-oidc-role"
  description        = "Keyless CI/CD deployment role assumed by GitHub Actions via OIDC"
  assume_role_policy = data.aws_iam_policy_document.github_oidc_trust.json
}

# ==============================================================================
# 3. Permissions for Terraform Remote State (+ .tflock), Artifacts & SSM
# ==============================================================================
data "aws_iam_policy_document" "github_state_and_artifacts" {
  statement {
    sid    = "ListProjectBuckets"
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:GetBucketLocation"
    ]
    resources = [
      aws_s3_bucket.tfstate.arn,
      aws_s3_bucket.artifacts.arn
    ]
  }

  statement {
    sid    = "ManageTerraformStateAndLockfile"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject"
    ]
    resources = [
      "${aws_s3_bucket.tfstate.arn}/*"
    ]
  }

  statement {
    sid    = "ManageBuildArtifacts"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject"
    ]
    resources = [
      "${aws_s3_bucket.artifacts.arn}/*"
    ]
  }

  statement {
    sid    = "ManageProjectSSMParameters"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:PutParameter",
      "ssm:DeleteParameter",
      "ssm:AddTagsToResource",
      "ssm:ListTagsForResource"
    ]
    resources = [
      "arn:aws:ssm:${var.aws_region}:${local.account_id}:parameter/${var.project_prefix}/*"
    ]
  }

  statement {
    sid       = "DescribeSSMParameters"
    effect    = "Allow"
    actions   = ["ssm:DescribeParameters"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "github_state_and_artifacts" {
  name   = "${var.project_prefix}-state-artifacts-policy"
  role   = aws_iam_role.github_deploy.id
  policy = data.aws_iam_policy_document.github_state_and_artifacts.json
}

# ==============================================================================
# 4. Permissions for Provisioning Infra, Keyless Ansible SSM & App Rollouts
# ==============================================================================
data "aws_iam_policy_document" "github_workload_deploy" {
  statement {
    sid    = "ManageCoreCloudServices"
    effect = "Allow"
    actions = [
      "ec2:*",
      "elasticloadbalancing:*",
      "autoscaling:*",
      "lambda:*",
      "apigateway:*",
      "dynamodb:*",
      "logs:*",
      "cloudwatch:*",
      "ssm:StartSession",
      "ssm:TerminateSession",
      "ssm:ResumeSession",
      "ssm:DescribeSessions",
      "ssm:GetConnectionStatus",
      "ssm:DescribeInstanceInformation"
    ]
    resources = ["*"]
  }

  statement {
    sid       = "AllowSSMOpenDataChannel"
    effect    = "Allow"
    actions   = ["ssmmessages:OpenDataChannel"]
    resources = ["arn:aws:ssm:${var.aws_region}:${local.account_id}:session/*"]
  }

  statement {
    sid    = "ManageUploadsS3Bucket"
    effect = "Allow"
    actions = [
      "s3:*"
    ]
    resources = [
      "arn:aws:s3:::${var.project_prefix}-uploads-${local.account_id}",
      "arn:aws:s3:::${var.project_prefix}-uploads-${local.account_id}/*"
    ]
  }

  statement {
    sid    = "ManageScopedProjectIAMRoles"
    effect = "Allow"
    actions = [
      "iam:CreateRole",
      "iam:DeleteRole",
      "iam:GetRole",
      "iam:UpdateRole",
      "iam:UpdateAssumeRolePolicy",
      "iam:TagRole",
      "iam:UntagRole",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies",
      "iam:PutRolePolicy",
      "iam:GetRolePolicy",
      "iam:DeleteRolePolicy",
      "iam:AttachRolePolicy",
      "iam:DetachRolePolicy",
      "iam:CreateInstanceProfile",
      "iam:DeleteInstanceProfile",
      "iam:GetInstanceProfile",
      "iam:AddRoleToInstanceProfile",
      "iam:RemoveRoleFromInstanceProfile",
      "iam:ListInstanceProfilesForRole",
      "iam:TagInstanceProfile",
      "iam:UntagInstanceProfile",
      "iam:PassRole"
    ]
    resources = [
      "arn:aws:iam::${local.account_id}:role/${var.project_prefix}-lambda-api-role",
      "arn:aws:iam::${local.account_id}:role/${var.project_prefix}-ec2-app-role",
      "arn:aws:iam::${local.account_id}:instance-profile/${var.project_prefix}-ec2-app-profile"
    ]
  }

  statement {
    sid    = "AllowEC2ServiceLinkedRoleCreation"
    effect = "Allow"
    actions = [
      "iam:CreateServiceLinkedRole"
    ]
    resources = [
      "arn:aws:iam::${local.account_id}:role/aws-service-role/autoscaling.amazonaws.com/*",
      "arn:aws:iam::${local.account_id}:role/aws-service-role/elasticloadbalancing.amazonaws.com/*"
    ]
  }
}

resource "aws_iam_role_policy" "github_workload_deploy" {
  name   = "${var.project_prefix}-workload-deploy-policy"
  role   = aws_iam_role.github_deploy.id
  policy = data.aws_iam_policy_document.github_workload_deploy.json
}