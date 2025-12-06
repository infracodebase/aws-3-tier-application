# Application Load Balancer Security Group
resource "aws_security_group" "alb" {
  name        = local.alb_sg_name
  description = "Security group for Application Load Balancer"
  vpc_id      = module.vpc.vpc_id

  tags = merge(local.common_tags, {
    Name = local.alb_sg_name
    Tier = "load-balancer"
  })
}

# ALB Security Group Rules (separate resources for better security)
resource "aws_security_group_rule" "alb_ingress_http" {
  type              = "ingress"
  from_port         = 80
  to_port           = 80
  protocol          = "tcp"
  cidr_blocks       = ["0.0.0.0/0"]
  description       = "HTTP from internet for redirect to HTTPS"
  security_group_id = aws_security_group.alb.id
}

resource "aws_security_group_rule" "alb_ingress_https" {
  type              = "ingress"
  from_port         = 443
  to_port           = 443
  protocol          = "tcp"
  cidr_blocks       = ["0.0.0.0/0"]
  description       = "HTTPS from internet"
  security_group_id = aws_security_group.alb.id
}

resource "aws_security_group_rule" "alb_egress_app" {
  type                     = "egress"
  from_port                = 8080
  to_port                  = 8080
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.app.id
  description              = "App communication to backend servers"
  security_group_id        = aws_security_group.alb.id
}

# Application Servers Security Group
resource "aws_security_group" "app" {
  name        = local.app_sg_name
  description = "Security group for application servers"
  vpc_id      = module.vpc.vpc_id

  tags = merge(local.common_tags, {
    Name = local.app_sg_name
    Tier = "application"
  })
}

# Application Security Group Rules
resource "aws_security_group_rule" "app_ingress_alb" {
  type                     = "ingress"
  from_port                = 8080
  to_port                  = 8080
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.alb.id
  description              = "App port from ALB"
  security_group_id        = aws_security_group.app.id
}

resource "aws_security_group_rule" "app_egress_db" {
  type                     = "egress"
  from_port                = 3306
  to_port                  = 3306
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.db.id
  description              = "MySQL to database"
  security_group_id        = aws_security_group.app.id
}

resource "aws_security_group_rule" "app_egress_vpc_endpoints" {
  type                     = "egress"
  from_port                = 443
  to_port                  = 443
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.vpc_endpoints.id
  description              = "HTTPS to VPC endpoints"
  security_group_id        = aws_security_group.app.id
}

resource "aws_security_group_rule" "app_egress_dns" {
  type              = "egress"
  from_port         = 53
  to_port           = 53
  protocol          = "udp"
  cidr_blocks       = [var.vpc_cidr]
  description       = "DNS resolution within VPC"
  security_group_id = aws_security_group.app.id
}

# Database Security Group
resource "aws_security_group" "db" {
  name        = local.db_sg_name
  description = "Security group for database servers"
  vpc_id      = module.vpc.vpc_id

  tags = merge(local.common_tags, {
    Name = local.db_sg_name
    Tier = "database"
  })
}

# Database Security Group Rules
resource "aws_security_group_rule" "db_ingress_app" {
  type                     = "ingress"
  from_port                = 3306
  to_port                  = 3306
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.app.id
  description              = "MySQL from app servers"
  security_group_id        = aws_security_group.db.id
}

# VPC Endpoints Security Group
resource "aws_security_group" "vpc_endpoints" {
  name        = "${local.name_prefix}-vpc-endpoints-sg"
  description = "Security group for VPC endpoints"
  vpc_id      = module.vpc.vpc_id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-vpc-endpoints-sg"
    Tier = "network"
  })
}

resource "aws_security_group_rule" "vpc_endpoints_ingress" {
  type                     = "ingress"
  from_port                = 443
  to_port                  = 443
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.app.id
  description              = "HTTPS from application servers"
  security_group_id        = aws_security_group.vpc_endpoints.id
}