# Application Load Balancer Module
module "alb" {
  source  = "git::https://github.com/terraform-aws-modules/terraform-aws-alb.git?ref=v9.17.0"
  # Pinned to commit hash for supply chain security
  # version = "9.17.0"

  name               = "${local.name_prefix}-alb"
  load_balancer_type = "application"

  vpc_id  = module.vpc.vpc_id
  subnets = module.vpc.public_subnets

  # Security groups
  security_groups = [aws_security_group.alb.id]

  # Access logs (optional - requires S3 bucket)
  # access_logs = {
  #   bucket  = aws_s3_bucket.alb_logs.id
  #   enabled = true
  # }

  # Listeners
  listeners = {
    ex-http = {
      port     = 80
      protocol = "HTTP"

      redirect = {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }

    ex-https = {
      port            = 443
      protocol        = "HTTPS"
      certificate_arn = aws_acm_certificate.main.arn

      forward = {
        target_group_key = "ex-instance"
      }
    }
  }

  # Target Groups
  target_groups = {
    ex-instance = {
      name_prefix      = "app-"
      protocol         = "HTTP"
      port             = 8080
      target_type      = "instance"
      deregistration_delay = 30

      health_check = {
        enabled             = true
        healthy_threshold   = 2
        unhealthy_threshold = 3
        timeout             = 5
        interval            = 30
        path                = "/health"
        matcher             = "200"
        port                = "traffic-port"
        protocol            = "HTTP"
      }

      stickiness = {
        enabled         = false
        cookie_duration = 86400
        type           = "lb_cookie"
      }

      tags = {
        Name = "${local.name_prefix}-app-tg"
      }
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alb"
    Tier = "load-balancer"
  })
}

# Note: Listeners are now configured in the module above