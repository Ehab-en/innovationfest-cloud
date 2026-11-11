locals {
  alb_suffix = aws_lb.app.arn_suffix
  tg_suffix  = aws_lb_target_group.app.arn_suffix

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6,
        properties = {
          title   = "ALB Request Count",
          region  = var.region,
          view    = "timeSeries",
          metrics = [["AWS/ApplicationELB", "RequestCount", "LoadBalancer", local.alb_suffix, { stat = "Sum" }]]
        }
      },
      {
        type = "metric", x = 12, y = 0, width = 12, height = 6,
        properties = {
          title   = "Target 5XX",
          region  = var.region,
          view    = "timeSeries",
          metrics = [["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", local.alb_suffix, { stat = "Sum" }]]
        }
      },
      {
        type = "metric", x = 0, y = 6, width = 12, height = 6,
        properties = {
          title   = "Healthy Host Count",
          region  = var.region,
          view    = "timeSeries",
          metrics = [["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", local.tg_suffix, "LoadBalancer", local.alb_suffix, { stat = "Average" }]]
        }
      },
      {
        type = "metric", x = 12, y = 6, width = 12, height = 6,
        properties = {
          title   = "ASG In-Service Instances",
          region  = var.region,
          view    = "timeSeries",
          metrics = [["AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", aws_autoscaling_group.app.name, { stat = "Average" }]]
        }
      },
      {
        type = "metric", x = 0, y = 12, width = 12, height = 6,
        properties = {
          title   = "EC2 CPU Utilization (ASG)",
          region  = var.region,
          view    = "timeSeries",
          metrics = [["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", aws_autoscaling_group.app.name, { stat = "Average" }]]
        }
      },
      {
        type = "metric", x = 12, y = 12, width = 12, height = 6,
        properties = {
          title  = "Lambda Validator Invocations / Errors",
          region = var.region,
          view   = "timeSeries",
          metrics = [
            ["AWS/Lambda", "Invocations", "FunctionName", aws_lambda_function.validator.function_name, { stat = "Sum" }],
            ["AWS/Lambda", "Errors", "FunctionName", aws_lambda_function.validator.function_name, { stat = "Sum" }]
          ]
        }
      }
    ]
  })
}

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${local.name}-dashboard"
  dashboard_body = local.dashboard_body
}
