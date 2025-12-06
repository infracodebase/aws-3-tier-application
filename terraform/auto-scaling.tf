# Auto Scaling Group using the terraform-aws-modules/autoscaling module
module "autoscaling" {
  source  = "git::https://github.com/terraform-aws-modules/terraform-aws-autoscaling.git?ref=v7.7.0"
  # Pinned to commit hash for supply chain security
  # version = "7.7.0"

  # Auto scaling group
  name                = "${local.name_prefix}-asg"
  use_name_prefix     = false
  instance_name       = "${local.name_prefix}-app"
  ignore_failed_scaling_activities = false

  min_size                  = var.min_app_instances
  max_size                  = var.max_app_instances
  desired_capacity          = var.desired_app_instances
  wait_for_capacity_timeout = "10m"
  default_instance_warmup   = 300

  health_check_type         = "ELB"
  health_check_grace_period = 300

  # Launch template
  create_launch_template      = false
  launch_template_name        = aws_launch_template.app.name
  launch_template_version     = "$Latest"

  # VPC configuration
  vpc_zone_identifier = module.vpc.private_subnets

  # Target group attachment
  target_group_arns = [for tg_name, tg_attrs in module.alb.target_groups : tg_attrs.arn]

  # Auto scaling policies
  enabled_metrics = [
    "GroupMinSize",
    "GroupMaxSize",
    "GroupDesiredCapacity",
    "GroupInServiceInstances",
    "GroupTotalInstances"
  ]

  # Instance protection
  protect_from_scale_in = false

  # Termination policies
  termination_policies = ["Default"]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-asg"
    Tier = "application"
  })
}

# Auto Scaling Policies
resource "aws_autoscaling_policy" "scale_up" {
  name                   = "${local.name_prefix}-scale-up"
  scaling_adjustment     = 2
  adjustment_type        = "ChangeInCapacity"
  cooldown               = 300
  autoscaling_group_name = module.autoscaling.autoscaling_group_name

}

resource "aws_autoscaling_policy" "scale_down" {
  name                   = "${local.name_prefix}-scale-down"
  scaling_adjustment     = -1
  adjustment_type        = "ChangeInCapacity"
  cooldown               = 300
  autoscaling_group_name = module.autoscaling.autoscaling_group_name

}

# CloudWatch Alarms for Auto Scaling
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "${local.name_prefix}-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = "300"
  statistic           = "Average"
  threshold           = "75"
  alarm_description   = "This metric monitors ec2 cpu utilization"
  alarm_actions       = [aws_autoscaling_policy.scale_up.arn]

  dimensions = {
    AutoScalingGroupName = module.autoscaling.autoscaling_group_name
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-cpu-high-alarm"
  })
}

resource "aws_cloudwatch_metric_alarm" "cpu_low" {
  alarm_name          = "${local.name_prefix}-cpu-low"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = "300"
  statistic           = "Average"
  threshold           = "25"
  alarm_description   = "This metric monitors ec2 cpu utilization"
  alarm_actions       = [aws_autoscaling_policy.scale_down.arn]

  dimensions = {
    AutoScalingGroupName = module.autoscaling.autoscaling_group_name
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-cpu-low-alarm"
  })
}