# RDS Parameter Group for MySQL optimization
resource "aws_db_parameter_group" "mysql" {
  family = "mysql8.0"
  name   = local.db_parameter_group_name

  parameter {
    name  = "innodb_buffer_pool_size"
    value = "{DBInstanceClassMemory*3/4}"
  }

  parameter {
    name  = "slow_query_log"
    value = "1"
  }

  parameter {
    name  = "long_query_time"
    value = "2"
  }

  parameter {
    name  = "general_log"
    value = "0"
  }

  parameter {
    name  = "require_secure_transport"
    value = "1"
  }

  tags = merge(local.common_tags, {
    Name = local.db_parameter_group_name
    Tier = "database"
  })

  lifecycle {
    create_before_destroy = true
  }
}

# RDS Option Group for SSL/TLS encryption in transit
resource "aws_db_option_group" "mysql" {
  name                     = "${local.name_prefix}-mysql-options"
  option_group_description = "Option group for MySQL with SSL/TLS"
  engine_name              = "mysql"
  major_engine_version     = "8.0"

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-mysql-options"
    Tier = "database"
  })

  lifecycle {
    create_before_destroy = true
  }
}

# RDS Master Database Instance
resource "aws_db_instance" "master" {
  identifier = "${local.name_prefix}-master-db"

  # Engine configuration
  engine                = "mysql"
  engine_version        = var.db_engine_version
  instance_class        = var.db_instance_class
  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = var.db_allocated_storage * 2
  storage_type          = "gp3"
  storage_encrypted     = true
  kms_key_id           = aws_kms_key.rds.arn

  # Database configuration
  db_name  = replace(var.project_name, "-", "")
  username = var.db_master_username
  password = random_password.db_master_password.result

  # Multi-AZ deployment for high availability
  multi_az = true

  # Network configuration
  db_subnet_group_name   = module.vpc.database_subnet_group_name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  port                   = 3306

  # Parameter and option groups
  parameter_group_name = aws_db_parameter_group.mysql.name
  option_group_name   = aws_db_option_group.mysql.name

  # Backup configuration
  backup_retention_period = 7
  backup_window          = "03:00-04:00"
  maintenance_window     = "Sun:04:00-Sun:05:00"
  copy_tags_to_snapshot  = true

  # Monitoring and performance
  monitoring_interval             = 60
  monitoring_role_arn            = aws_iam_role.rds_enhanced_monitoring.arn
  performance_insights_enabled   = true
  performance_insights_retention_period = 7
  performance_insights_kms_key_id = aws_kms_key.rds.arn

  # Security and compliance
  deletion_protection = var.enable_deletion_protection
  skip_final_snapshot = !var.enable_deletion_protection
  final_snapshot_identifier = var.enable_deletion_protection ? "${local.name_prefix}-master-db-final-snapshot-${formatdate("YYYY-MM-DD-hhmm", timestamp())}" : null

  # IAM database authentication
  iam_database_authentication_enabled = true

  # Auto minor version upgrade
  auto_minor_version_upgrade = true

  # Enable logging
  enabled_cloudwatch_logs_exports = ["error", "general", "slowquery"]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-master-db"
    Tier = "database"
    Role = "master"
  })

  depends_on = [aws_iam_role_policy_attachment.rds_enhanced_monitoring]
}

# RDS Read Replica 1
resource "aws_db_instance" "read_replica_1" {
  identifier = "${local.name_prefix}-read-replica-1"

  # Replica configuration
  replicate_source_db = aws_db_instance.master.identifier
  instance_class      = var.db_instance_class

  # Network configuration (inherits from master but can override AZ)
  availability_zone = var.availability_zones[1]
  multi_az         = false # Read replicas cannot be Multi-AZ

  # Encryption (explicit for compliance)
  storage_encrypted = true
  kms_key_id       = aws_kms_key.rds.arn

  # Enable logging for read replica
  enabled_cloudwatch_logs_exports = ["error", "general", "slowquery"]

  # Monitoring and performance
  monitoring_interval             = 60
  monitoring_role_arn            = aws_iam_role.rds_enhanced_monitoring.arn
  performance_insights_enabled   = true
  performance_insights_retention_period = 7
  performance_insights_kms_key_id = aws_kms_key.rds.arn

  # Security and compliance
  deletion_protection = var.enable_deletion_protection
  skip_final_snapshot = !var.enable_deletion_protection
  final_snapshot_identifier = var.enable_deletion_protection ? "${local.name_prefix}-read-replica-1-final-snapshot-${formatdate("YYYY-MM-DD-hhmm", timestamp())}" : null
  copy_tags_to_snapshot = true

  # Auto minor version upgrade
  auto_minor_version_upgrade = true

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-read-replica-1"
    Tier = "database"
    Role = "read-replica"
  })

  depends_on = [aws_db_instance.master]
}

# RDS Read Replica 2
resource "aws_db_instance" "read_replica_2" {
  identifier = "${local.name_prefix}-read-replica-2"

  # Replica configuration
  replicate_source_db = aws_db_instance.master.identifier
  instance_class      = var.db_instance_class

  # Network configuration (inherits from master but can override AZ)
  availability_zone = var.availability_zones[2]
  multi_az         = false # Read replicas cannot be Multi-AZ

  # Encryption (explicit for compliance)
  storage_encrypted = true
  kms_key_id       = aws_kms_key.rds.arn

  # Enable logging for read replica
  enabled_cloudwatch_logs_exports = ["error", "general", "slowquery"]

  # Monitoring and performance
  monitoring_interval             = 60
  monitoring_role_arn            = aws_iam_role.rds_enhanced_monitoring.arn
  performance_insights_enabled   = true
  performance_insights_retention_period = 7
  performance_insights_kms_key_id = aws_kms_key.rds.arn

  # Security and compliance
  deletion_protection = var.enable_deletion_protection
  skip_final_snapshot = !var.enable_deletion_protection
  final_snapshot_identifier = var.enable_deletion_protection ? "${local.name_prefix}-read-replica-2-final-snapshot-${formatdate("YYYY-MM-DD-hhmm", timestamp())}" : null
  copy_tags_to_snapshot = true

  # Auto minor version upgrade
  auto_minor_version_upgrade = true

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-read-replica-2"
    Tier = "database"
    Role = "read-replica"
  })

  depends_on = [aws_db_instance.master]
}

# IAM Role for RDS Enhanced Monitoring
resource "aws_iam_role" "rds_enhanced_monitoring" {
  name = "${local.name_prefix}-rds-monitoring-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "monitoring.rds.amazonaws.com"
        }
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-rds-monitoring-role"
  })
}

# Attach the Amazon RDS Enhanced Monitoring policy
resource "aws_iam_role_policy_attachment" "rds_enhanced_monitoring" {
  role       = aws_iam_role.rds_enhanced_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}