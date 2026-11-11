output "alb_dns_name" {
  description = "Public URL of the app (http://)."
  value       = "http://${aws_lb.app.dns_name}"
}

output "submissions_bucket" {
  value = aws_s3_bucket.submissions.id
}

output "artifacts_bucket" {
  value = aws_s3_bucket.artifacts.id
}

output "users_table" {
  value = aws_dynamodb_table.users.name
}

output "submissions_table" {
  value = aws_dynamodb_table.submissions.name
}

output "auditor_role_arn" {
  description = "Read-only role for the AccessDenied demo (deny_test.sh)."
  value       = aws_iam_role.auditor.arn
}

output "asg_name" {
  value = aws_autoscaling_group.app.name
}

output "dashboard_name" {
  value = aws_cloudwatch_dashboard.main.dashboard_name
}

output "region" {
  value = var.region
}
