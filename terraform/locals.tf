locals {
  # Common tags applied to all resources
  common_tags = {
    Environment   = var.environment
    Project       = var.project_name
    ManagedBy     = "terraform"
    Architecture  = "three-tier"
    CreatedDate   = formatdate("YYYY-MM-DD", timestamp())
  }

  # Naming convention
  name_prefix = "${var.project_name}-${var.environment}"

  # Database configuration
  db_subnet_group_name = "${local.name_prefix}-db-subnet-group"
  db_parameter_group_name = "${local.name_prefix}-db-params"

  # Security group names
  alb_sg_name = "${local.name_prefix}-alb-sg"
  app_sg_name = "${local.name_prefix}-app-sg"
  db_sg_name  = "${local.name_prefix}-db-sg"

  # Route53 zone (if you have a domain)
  # domain_name = "example.com"  # Uncomment and set your domain
}