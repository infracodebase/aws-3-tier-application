aws_region = "us-west-2"
environment = "prod"
project_name = "three-tier-app"

# Ensure AZs are consistent
availability_zones = ["us-west-2a", "us-west-2b", "us-west-2c"]

# Fix public subnets
public_subnet_cidrs = ["10.0.1.0/24", "10.0.2.0/24"]

# App subnets
private_app_subnet_cidrs = ["10.0.10.0/24", "10.0.20.0/24", "10.0.30.0/24"]

# DB subnets
private_db_subnet_cidrs = ["10.0.101.0/24", "10.0.102.0/24", "10.0.103.0/24"]