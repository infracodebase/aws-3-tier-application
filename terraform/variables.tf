variable "aws_region" {
  type        = string
  description = "AWS region for infrastructure deployment"
  default     = "us-west-2"
}

variable "environment" {
  type        = string
  description = "Environment name (e.g., dev, staging, prod)"
  default     = "prod"
}

variable "project_name" {
  type        = string
  description = "Name of the project for resource naming"
  default     = "three-tier-app"
}

variable "vpc_cidr" {
  type        = string
  description = "CIDR block for the VPC"
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  type        = list(string)
  description = "List of availability zones to use"
  default     = ["us-west-2a", "us-west-2b", "us-west-2c"]
}

variable "public_subnet_cidrs" {
  type        = list(string)
  description = "CIDR blocks for public subnets"
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_app_subnet_cidrs" {
  type        = list(string)
  description = "CIDR blocks for private application subnets"
  default     = ["10.0.10.0/24", "10.0.20.0/24", "10.0.30.0/24"]
}

variable "private_db_subnet_cidrs" {
  type        = list(string)
  description = "CIDR blocks for private database subnets"
  default     = ["10.0.101.0/24", "10.0.102.0/24", "10.0.103.0/24"]
}

variable "instance_type" {
  type        = string
  description = "EC2 instance type for application servers"
  default     = "t3.medium"

  validation {
    condition = contains([
      "t3.small", "t3.medium", "t3.large",
      "m5.large", "m5.xlarge", "m5.2xlarge",
      "c5.large", "c5.xlarge", "c5.2xlarge"
    ], var.instance_type)
    error_message = "Instance type must be a valid EC2 instance type."
  }
}

variable "min_app_instances" {
  type        = number
  description = "Minimum number of application instances in ASG"
  default     = 3

  validation {
    condition     = var.min_app_instances >= 2
    error_message = "Minimum instances must be at least 2 for high availability."
  }
}

variable "max_app_instances" {
  type        = number
  description = "Maximum number of application instances in ASG"
  default     = 9

  validation {
    condition     = var.max_app_instances >= var.min_app_instances
    error_message = "Maximum instances must be greater than or equal to minimum instances."
  }
}

variable "desired_app_instances" {
  type        = number
  description = "Desired number of application instances in ASG"
  default     = 6

  validation {
    condition     = var.desired_app_instances >= var.min_app_instances && var.desired_app_instances <= var.max_app_instances
    error_message = "Desired instances must be between minimum and maximum instances."
  }
}

variable "db_instance_class" {
  type        = string
  description = "RDS instance class for database"
  default     = "db.t3.medium"
}

variable "db_allocated_storage" {
  type        = number
  description = "Allocated storage for RDS instances (GB)"
  default     = 100
}

variable "db_engine_version" {
  type        = string
  description = "MySQL engine version for RDS"
  default     = "8.0.35"
}

variable "db_master_username" {
  type        = string
  description = "Master username for RDS instance"
  default     = "admin"
}

variable "enable_deletion_protection" {
  type        = bool
  description = "Enable deletion protection for critical resources"
  default     = true
}

variable "domain_name" {
  type        = string
  description = "Domain name for SSL certificate (leave empty for self-signed cert)"
  default     = ""
}