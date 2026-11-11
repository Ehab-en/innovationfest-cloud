# On-demand tables with Point-in-Time Recovery (required for the DR restore test).

resource "aws_dynamodb_table" "users" {
  name         = "${local.name}-users"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "username"

  attribute {
    name = "username"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }

  tags = { Name = "${local.name}-users" }
}

resource "aws_dynamodb_table" "submissions" {
  name         = "${local.name}-submissions"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "submission_id"

  attribute {
    name = "submission_id"
    type = "S"
  }
  attribute {
    name = "team_id"
    type = "S"
  }
  attribute {
    name = "assigned_judge"
    type = "S"
  }

  # Student view: query own team's submissions.
  global_secondary_index {
    name            = "team_id-index"
    hash_key        = "team_id"
    projection_type = "ALL"
  }

  # Judge view: query submissions assigned to them.
  global_secondary_index {
    name            = "assigned_judge-index"
    hash_key        = "assigned_judge"
    projection_type = "ALL"
  }

  point_in_time_recovery {
    enabled = true
  }

  tags = { Name = "${local.name}-submissions" }
}
