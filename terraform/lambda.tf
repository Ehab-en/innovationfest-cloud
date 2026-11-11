data "archive_file" "validator" {
  type        = "zip"
  source_file = "${path.module}/../lambda/validator.py"
  output_path = "${path.module}/build/validator.zip"
}

resource "aws_cloudwatch_log_group" "validator" {
  name              = "/aws/lambda/${local.name}-validator"
  retention_in_days = 14
  tags              = { Name = "${local.name}-validator-logs" }
}

resource "aws_lambda_function" "validator" {
  function_name    = "${local.name}-validator"
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.12"
  handler          = "validator.handler"
  filename         = data.archive_file.validator.output_path
  source_code_hash = data.archive_file.validator.output_base64sha256
  timeout          = 30
  memory_size      = 128

  environment {
    variables = {
      SUBMISSIONS_TABLE = aws_dynamodb_table.submissions.name
      MAX_BYTES         = "10485760" # 10 MB
    }
  }

  depends_on = [aws_cloudwatch_log_group.validator]
  tags       = { Name = "${local.name}-validator" }
}

resource "aws_lambda_permission" "allow_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.validator.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.submissions.arn
}
