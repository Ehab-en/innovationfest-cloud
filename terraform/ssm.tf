# Session-cookie signing secret. Generated here, stored as a SecureString, and
# read by the Flask app at boot. Never hardcoded in code or committed.
resource "random_password" "session_secret" {
  length  = 48
  special = false
}

resource "aws_ssm_parameter" "session_secret" {
  name        = "/${local.name}/session-secret"
  description = "Flask session cookie signing secret"
  type        = "SecureString"
  value       = random_password.session_secret.result

  tags = { Name = "${local.name}-session-secret" }
}
