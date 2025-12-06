# IAM Role for EC2 instances
resource "aws_iam_role" "app_instance_role" {
  name = "${local.name_prefix}-app-instance-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-instance-role"
  })
}

# IAM Instance Profile
resource "aws_iam_instance_profile" "app_instance_profile" {
  name = "${local.name_prefix}-app-instance-profile"
  role = aws_iam_role.app_instance_role.name

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-instance-profile"
  })
}

# Attach SSM managed policy for session manager access
resource "aws_iam_role_policy_attachment" "app_ssm_policy" {
  role       = aws_iam_role.app_instance_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Attach CloudWatch agent policy
resource "aws_iam_role_policy_attachment" "app_cloudwatch_policy" {
  role       = aws_iam_role.app_instance_role.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

# Generate random password for database
resource "random_password" "db_master_password" {
  length  = 16
  special = true
}

# Store database password in AWS Secrets Manager
resource "aws_secretsmanager_secret" "db_credentials" {
  name                    = "${local.name_prefix}-db-credentials"
  description             = "Database credentials for ${var.project_name}"
  kms_key_id             = aws_kms_key.secrets.arn
  recovery_window_in_days = var.enable_deletion_protection ? 30 : 0

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-db-credentials"
  })
}

resource "aws_secretsmanager_secret_version" "db_credentials" {
  secret_id = aws_secretsmanager_secret.db_credentials.id
  secret_string = jsonencode({
    username = var.db_master_username
    password = random_password.db_master_password.result
    endpoint = aws_db_instance.master.endpoint
    port     = aws_db_instance.master.port
    dbname   = aws_db_instance.master.db_name
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}

# IAM role for automatic rotation
resource "aws_iam_role" "secrets_rotation" {
  name = "${local.name_prefix}-secrets-rotation-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-secrets-rotation-role"
  })
}

# Policy for secrets rotation
resource "aws_iam_role_policy" "secrets_rotation" {
  name = "${local.name_prefix}-secrets-rotation-policy"
  role = aws_iam_role.secrets_rotation.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:DescribeSecret",
          "secretsmanager:GetSecretValue",
          "secretsmanager:PutSecretValue",
          "secretsmanager:UpdateSecretVersionStage"
        ]
        Resource = aws_secretsmanager_secret.db_credentials.arn
      },
      {
        Effect = "Allow"
        Action = [
          "rds:DescribeDBInstances",
          "rds:ModifyDBInstance"
        ]
        Resource = [
          aws_db_instance.master.arn,
          aws_db_instance.read_replica_1.arn,
          aws_db_instance.read_replica_2.arn
        ]
      }
    ]
  })
}

# Enable automatic rotation (commented out as it requires Lambda function setup)
# resource "aws_secretsmanager_secret_rotation" "db_credentials" {
#   secret_id           = aws_secretsmanager_secret.db_credentials.id
#   rotation_lambda_arn = aws_lambda_function.secrets_rotation.arn
#
#   rotation_rules {
#     automatically_after_days = 30
#   }
# }

# User data script for application servers
locals {
  user_data = base64encode(templatefile("${path.module}/scripts/user_data.sh", {
    db_secret_name = aws_secretsmanager_secret.db_credentials.name
    aws_region     = var.aws_region
    environment    = var.environment
    project_name   = var.project_name
    PROJECT_NAME   = upper(replace(var.project_name, "-", "_"))
    ENVIRONMENT    = upper(var.environment)
    AWS_REGION     = var.aws_region
    DB_SECRET_NAME = aws_secretsmanager_secret.db_credentials.name
  }))
}

# Launch Template for Auto Scaling Group
resource "aws_launch_template" "app" {
  name_prefix   = "${local.name_prefix}-app-"
  description   = "Launch template for application servers"
  image_id      = data.aws_ami.amazon_linux.id
  instance_type = var.instance_type

  vpc_security_group_ids = [aws_security_group.app.id]

  iam_instance_profile {
    name = aws_iam_instance_profile.app_instance_profile.name
  }

  user_data = local.user_data

  # Instance metadata service configuration (IMDSv2)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "enabled"
  }

  # EBS optimization
  ebs_optimized = true

  # Root volume configuration
  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_type           = "gp3"
      volume_size           = 20
      encrypted             = true
      kms_key_id           = aws_kms_key.ebs.arn
      delete_on_termination = true
    }
  }

  # Network interface configuration
  network_interfaces {
    associate_public_ip_address = false
    security_groups             = [aws_security_group.app.id]
    delete_on_termination       = true
  }

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.common_tags, {
      Name = "${local.name_prefix}-app-instance"
      Tier = "application"
    })
  }

  tag_specifications {
    resource_type = "volume"
    tags = merge(local.common_tags, {
      Name = "${local.name_prefix}-app-volume"
      Tier = "application"
    })
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-app-launch-template"
  })

  lifecycle {
    create_before_destroy = true
  }
}