# Application Load Balancer Security Group
resource "aws_security_group" "alb" {
  name        = local.alb_sg_name
  description = "Security group for Application Load Balancer"
  vpc_id      = module.vpc.vpc_id

  # HTTP access from internet
  ingress {
    description = "HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTPS access from internet
  ingress {
    description = "HTTPS from internet"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow outbound traffic to VPC only
  egress {
    description = "HTTP to application servers"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  # Removed all outbound internet access - ALB only needs to reach app servers

  tags = merge(local.common_tags, {
    Name = local.alb_sg_name
    Tier = "load-balancer"
  })
}

# Application Servers Security Group
resource "aws_security_group" "app" {
  name        = local.app_sg_name
  description = "Security group for application servers"
  vpc_id      = module.vpc.vpc_id

  # HTTP access from ALB
  ingress {
    description     = "HTTP from ALB"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  # HTTPS access from ALB
  ingress {
    description     = "HTTPS from ALB"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  # Custom application port from ALB
  ingress {
    description     = "App port from ALB"
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  # SSH access (uncomment and restrict CIDR as needed)
  # ingress {
  #   description = "SSH from bastion"
  #   from_port   = 22
  #   to_port     = 22
  #   protocol    = "tcp"
  #   cidr_blocks = ["10.0.0.0/16"]  # Restrict to VPC or specific CIDR
  # }

  # Restricted outbound traffic
  # No internet egress - all AWS services accessed via VPC endpoints
  # DNS is handled by VPC DNS resolver

  tags = merge(local.common_tags, {
    Name = local.app_sg_name
    Tier = "application"
  })
}

# Database Security Group
resource "aws_security_group" "db" {
  name        = local.db_sg_name
  description = "Security group for database servers"
  vpc_id      = module.vpc.vpc_id

  # MySQL access from application servers
  ingress {
    description     = "MySQL from app servers"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]
  }

  # No outbound rules needed for RDS (managed by AWS)

  tags = merge(local.common_tags, {
    Name = local.db_sg_name
    Tier = "database"
  })
}