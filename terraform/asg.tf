locals {
  user_data = base64encode(templatefile("${path.module}/user_data.sh.tftpl", {
    region             = var.region
    artifact_bucket    = aws_s3_bucket.artifacts.id
    app_key            = aws_s3_object.app.key
    submissions_bucket = aws_s3_bucket.submissions.id
    users_table        = aws_dynamodb_table.users.name
    submissions_table  = aws_dynamodb_table.submissions.name
    ssm_secret_param   = aws_ssm_parameter.session_secret.name
    app_port           = var.app_port
  }))
}

resource "aws_launch_template" "app" {
  name_prefix   = "${local.name}-lt-"
  image_id      = data.aws_ssm_parameter.al2023.value
  instance_type = var.instance_type
  user_data     = local.user_data

  iam_instance_profile {
    arn = aws_iam_instance_profile.ec2.arn
  }

  vpc_security_group_ids = [aws_security_group.app.id]

  # Enforce IMDSv2.
  metadata_options {
    http_tokens                 = "required"
    http_endpoint               = "enabled"
    http_put_response_hop_limit = 2
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "${local.name}-app"
    }
  }

  tags = { Name = "${local.name}-lt" }
}

resource "aws_autoscaling_group" "app" {
  name                      = "${local.name}-asg"
  min_size                  = var.asg_min
  desired_capacity          = var.asg_desired
  max_size                  = var.asg_max
  vpc_zone_identifier       = aws_subnet.private[*].id
  target_group_arns         = [aws_lb_target_group.app.arn]
  health_check_type         = "ELB"
  health_check_grace_period = 90
  default_cooldown          = 30

  # Publish ASG group metrics to CloudWatch (needed for the dashboard's
  # "ASG In-Service Instances" widget and scaling evidence graphs).
  metrics_granularity = "1Minute"
  enabled_metrics = [
    "GroupInServiceInstances",
    "GroupDesiredCapacity",
    "GroupMinSize",
    "GroupMaxSize",
    "GroupPendingInstances",
    "GroupTerminatingInstances",
  ]

  launch_template {
    id      = aws_launch_template.app.id
    version = "$Latest"
  }

  # New app artifact -> rolling instance refresh.
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
    triggers = ["tag"]
  }

  tag {
    key                 = "Name"
    value               = "${local.name}-app"
    propagate_at_launch = true
  }

  tag {
    key                 = "Project"
    value               = var.project
    propagate_at_launch = true
  }

  # Changes to the app artifact key roll the fleet.
  tag {
    key                 = "AppVersion"
    value               = aws_s3_object.app.key
    propagate_at_launch = true
  }

  lifecycle {
    create_before_destroy = true
  }
}

# Target tracking: keep average CPU at 50%. Short warmup for a snappy demo.
resource "aws_autoscaling_policy" "cpu" {
  name                      = "${local.name}-cpu-target"
  autoscaling_group_name    = aws_autoscaling_group.app.name
  policy_type               = "TargetTrackingScaling"
  estimated_instance_warmup = 60

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 50
  }
}
