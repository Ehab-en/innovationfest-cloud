# ===========================================================================
# EC2 app role — least privilege:
#   - PutObject/GetObject only under submissions/* in the submissions bucket
#   - GetObject on the artifact bucket (pull app code)
#   - CRUD only on the users + submissions tables (and their indexes)
#   - GetParameter on exactly one SSM parameter (the session secret)
#   - SSM managed-instance core (Session Manager, no SSH)
# ===========================================================================
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2" {
  name               = "${local.name}-ec2-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
  tags               = { Name = "${local.name}-ec2-role" }
}

# Session Manager connectivity.
resource "aws_iam_role_policy_attachment" "ec2_ssm_core" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "ec2_app" {
  statement {
    sid       = "SubmissionsObjects"
    actions   = ["s3:PutObject", "s3:GetObject"]
    resources = ["${aws_s3_bucket.submissions.arn}/submissions/*"]
  }

  statement {
    sid       = "SubmissionsList"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.submissions.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["submissions/*"]
    }
  }

  statement {
    sid       = "ArtifactRead"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.artifacts.arn}/*"]
  }

  statement {
    sid = "SubmissionsAndUsersTables"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:PutItem",
      "dynamodb:UpdateItem",
      "dynamodb:Query",
      "dynamodb:Scan",
    ]
    resources = [
      aws_dynamodb_table.users.arn,
      aws_dynamodb_table.submissions.arn,
      "${aws_dynamodb_table.submissions.arn}/index/*",
    ]
  }

  statement {
    sid       = "ReadSessionSecret"
    actions   = ["ssm:GetParameter"]
    resources = [aws_ssm_parameter.session_secret.arn]
  }
}

resource "aws_iam_role_policy" "ec2_app" {
  name   = "${local.name}-ec2-app"
  role   = aws_iam_role.ec2.id
  policy = data.aws_iam_policy_document.ec2_app.json
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${local.name}-ec2-profile"
  role = aws_iam_role.ec2.name
}

# ===========================================================================
# Lambda validator role — least privilege:
#   - write its own CloudWatch Logs
#   - GetObject on submissions/* (read first bytes + size)
#   - UpdateItem on the submissions table only
# ===========================================================================
data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${local.name}-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
  tags               = { Name = "${local.name}-lambda-role" }
}

data "aws_iam_policy_document" "lambda_policy" {
  statement {
    sid = "Logs"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = [
      "arn:aws:logs:${var.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/${local.name}-validator",
      "arn:aws:logs:${var.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/${local.name}-validator:*",
    ]
  }

  statement {
    sid       = "ReadSubmissionObjects"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.submissions.arn}/submissions/*"]
  }

  statement {
    sid       = "UpdateSubmissionStatus"
    actions   = ["dynamodb:UpdateItem"]
    resources = [aws_dynamodb_table.submissions.arn]
  }
}

resource "aws_iam_role_policy" "lambda_policy" {
  name   = "${local.name}-lambda-policy"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda_policy.json
}

# ===========================================================================
# Auditor role — read-only, assumable by this account's principals.
# Used by deny_test.sh: assume this role, attempt an S3 delete -> AccessDenied.
# ===========================================================================
data "aws_iam_policy_document" "auditor_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }
}

resource "aws_iam_role" "auditor" {
  name               = "${local.name}-auditor"
  assume_role_policy = data.aws_iam_policy_document.auditor_assume.json
  tags               = { Name = "${local.name}-auditor" }
}

resource "aws_iam_role_policy_attachment" "auditor_readonly" {
  role       = aws_iam_role.auditor.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}
