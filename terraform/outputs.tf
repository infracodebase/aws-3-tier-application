output "vpc_id" {
  description = "ID of the VPC"
  value       = module.vpc.vpc_id
}

output "vpc_cidr_block" {
  description = "CIDR block of the VPC"
  value       = module.vpc.vpc_cidr_block
}

output "public_subnets" {
  description = "List of IDs of public subnets"
  value       = module.vpc.public_subnets
}

output "private_app_subnets" {
  description = "List of IDs of private application subnets"
  value       = slice(module.vpc.private_subnets, 0, length(var.private_app_subnet_cidrs))
}

output "private_db_subnets" {
  description = "List of IDs of private database subnets"
  value       = module.vpc.database_subnets
}

output "load_balancer_dns_name" {
  description = "DNS name of the load balancer"
  value       = module.alb.dns_name
}

output "load_balancer_zone_id" {
  description = "Zone ID of the load balancer"
  value       = module.alb.zone_id
}

output "load_balancer_arn" {
  description = "ARN of the load balancer"
  value       = module.alb.arn
}

output "target_group_arns" {
  description = "ARNs of the target groups"
  value       = [for tg_name, tg_attrs in module.alb.target_groups : tg_attrs.arn]
}

output "autoscaling_group_name" {
  description = "Name of the Auto Scaling Group"
  value       = module.autoscaling.autoscaling_group_name
}

output "autoscaling_group_arn" {
  description = "ARN of the Auto Scaling Group"
  value       = module.autoscaling.autoscaling_group_arn
}

output "launch_template_id" {
  description = "ID of the launch template"
  value       = aws_launch_template.app.id
}

output "launch_template_latest_version" {
  description = "Latest version of the launch template"
  value       = aws_launch_template.app.latest_version
}

output "database_master_endpoint" {
  description = "RDS master instance endpoint"
  value       = aws_db_instance.master.endpoint
}

output "database_master_port" {
  description = "RDS master instance port"
  value       = aws_db_instance.master.port
}

output "database_read_replica_1_endpoint" {
  description = "RDS read replica 1 endpoint"
  value       = aws_db_instance.read_replica_1.endpoint
}

output "database_read_replica_2_endpoint" {
  description = "RDS read replica 2 endpoint"
  value       = aws_db_instance.read_replica_2.endpoint
}

output "database_credentials_secret_arn" {
  description = "ARN of the database credentials secret"
  value       = aws_secretsmanager_secret.db_credentials.arn
  sensitive   = true
}

output "security_group_alb_id" {
  description = "ID of the ALB security group"
  value       = aws_security_group.alb.id
}

output "security_group_app_id" {
  description = "ID of the application security group"
  value       = aws_security_group.app.id
}

output "security_group_db_id" {
  description = "ID of the database security group"
  value       = aws_security_group.db.id
}

output "application_url" {
  description = "URL to access the application"
  value       = "http://${module.alb.dns_name}"
}