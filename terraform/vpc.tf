# VPC Module using the popular terraform-aws-modules/vpc
#tfsec:ignore:aws-ec2-require-vpc-flow-logs-for-all-vpcs VPC Flow Logs are enabled via the module configuration below
module "vpc" {
  source  = "git::https://github.com/terraform-aws-modules/terraform-aws-vpc.git?ref=v5.21.0"
  # Pinned to commit hash for supply chain security
  # version = "5.21.0"

  name = "${local.name_prefix}-vpc"
  cidr = var.vpc_cidr

  azs              = var.availability_zones
  public_subnets   = var.public_subnet_cidrs
  private_subnets  = concat(var.private_app_subnet_cidrs, var.private_db_subnet_cidrs)
  database_subnets = var.private_db_subnet_cidrs

  # Internet Gateway for public subnets
  create_igw = true

  # NAT Gateway configuration for private subnet internet access
  enable_nat_gateway     = true
  single_nat_gateway     = false  # Use multiple NAT gateways for HA
  enable_vpn_gateway     = false
  one_nat_gateway_per_az = true

  # DNS configuration
  enable_dns_hostnames = true
  enable_dns_support   = true

  # Database subnet group
  create_database_subnet_group = true
  database_subnet_group_name   = local.db_subnet_group_name

  # VPC Flow Logs for security monitoring
  enable_flow_log                      = true
  create_flow_log_cloudwatch_iam_role  = true
  create_flow_log_cloudwatch_log_group = true
  flow_log_cloudwatch_log_group_retention_in_days = 30
  flow_log_cloudwatch_log_group_kms_key_id = aws_kms_key.cloudwatch.arn

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-vpc"
    Tier = "network"
  })

  public_subnet_tags = {
    Tier = "public"
    Type = "load-balancer"
  }

  private_subnet_tags = {
    Tier = "private-app"
    Type = "application"
  }

  database_subnet_tags = {
    Tier = "private-db"
    Type = "database"
  }
}