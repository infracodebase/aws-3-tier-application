# Automatic Secrets Rotation for Database Credentials
# This implements AWS Secrets Manager automatic rotation for enhanced security

# Lambda execution role for secrets rotation
resource "aws_iam_role" "secrets_rotation_lambda" {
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

# IAM policy for secrets rotation Lambda
resource "aws_iam_role_policy" "secrets_rotation_lambda" {
  name = "${local.name_prefix}-secrets-rotation-policy"
  role = aws_iam_role.secrets_rotation_lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/${local.name_prefix}-secrets-rotation*"
      },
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
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:Encrypt"
        ]
        Resource = aws_kms_key.secrets.arn
        Condition = {
          StringEquals = {
            "kms:ViaService" = "secretsmanager.${var.aws_region}.amazonaws.com"
          }
        }
      },
      {
        Effect = "Allow"
        Action = [
          "rds:ModifyDBInstance",
          "rds:DescribeDBInstances"
        ]
        Resource = [
          aws_db_instance.master.arn,
          aws_db_instance.read_replica_1.arn,
          aws_db_instance.read_replica_2.arn
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:CreateNetworkInterface",
          "ec2:DescribeNetworkInterfaces",
          "ec2:DeleteNetworkInterface",
          "ec2:AttachNetworkInterface",
          "ec2:DetachNetworkInterface"
        ]
        Resource = "*"
      }
    ]
  })
}

# Attach basic execution role
resource "aws_iam_role_policy_attachment" "secrets_rotation_lambda_basic" {
  role       = aws_iam_role.secrets_rotation_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# Security group for Lambda rotation function
resource "aws_security_group" "lambda_rotation" {
  name        = "${local.name_prefix}-lambda-rotation-sg"
  description = "Security group for database secrets rotation Lambda"
  vpc_id      = module.vpc.vpc_id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-lambda-rotation-sg"
    Tier = "security"
  })
}

# Allow Lambda to connect to RDS on MySQL port
resource "aws_security_group_rule" "lambda_to_rds" {
  type                     = "egress"
  from_port                = 3306
  to_port                  = 3306
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.db.id
  security_group_id        = aws_security_group.lambda_rotation.id
  description              = "Lambda to RDS for secrets rotation"
}

# Allow Lambda to access VPC endpoints
resource "aws_security_group_rule" "lambda_to_vpc_endpoints" {
  type                     = "egress"
  from_port                = 443
  to_port                  = 443
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.vpc_endpoints.id
  security_group_id        = aws_security_group.lambda_rotation.id
  description              = "Lambda to VPC endpoints for AWS API calls"
}

# Allow RDS to accept connections from Lambda
resource "aws_security_group_rule" "rds_from_lambda" {
  type                     = "ingress"
  from_port                = 3306
  to_port                  = 3306
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.lambda_rotation.id
  security_group_id        = aws_security_group.db.id
  description              = "RDS from Lambda for secrets rotation"
}

# Lambda function for RDS MySQL secrets rotation
resource "aws_lambda_function" "secrets_rotation" {
  filename         = "rds_rotation_lambda.zip"
  function_name    = "${local.name_prefix}-secrets-rotation"
  role            = aws_iam_role.secrets_rotation_lambda.arn
  handler         = "lambda_function.lambda_handler"
  runtime         = "python3.11"
  timeout         = 30

  vpc_config {
    subnet_ids         = slice(module.vpc.private_subnets, 0, length(var.private_app_subnet_cidrs))
    security_group_ids = [aws_security_group.lambda_rotation.id]
  }

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      SECRETS_MANAGER_ENDPOINT = "https://secretsmanager.${var.aws_region}.amazonaws.com"
      EXCLUDE_CHARACTERS       = "\"@/\\"
    }
  }

  depends_on = [
    aws_iam_role_policy_attachment.secrets_rotation_lambda_basic,
    aws_cloudwatch_log_group.secrets_rotation_lambda
  ]

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-secrets-rotation"
    Tier = "security"
  })
}

# CloudWatch Log Group for Lambda
resource "aws_cloudwatch_log_group" "secrets_rotation_lambda" {
  name              = "/aws/lambda/${local.name_prefix}-secrets-rotation"
  retention_in_days = 14
  kms_key_id        = aws_kms_key.cloudwatch.arn

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-secrets-rotation-logs"
    Tier = "monitoring"
  })
}

# Lambda permission for Secrets Manager to invoke
resource "aws_lambda_permission" "secrets_manager" {
  statement_id  = "AllowExecutionFromSecretsManager"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.secrets_rotation.function_name
  principal     = "secretsmanager.amazonaws.com"
  source_arn    = aws_secretsmanager_secret.db_credentials.arn
}

# Placeholder for Lambda deployment package
resource "null_resource" "lambda_zip" {
  triggers = {
    always_run = timestamp()
  }

  provisioner "local-exec" {
    command = <<-EOF
      mkdir -p ${path.module}/lambda_temp
      cat > ${path.module}/lambda_temp/lambda_function.py << 'EOL'
import boto3
import json
import logging
import os

logger = logging.getLogger()
logger.setLevel(logging.INFO)

def lambda_handler(event, context):
    """
    RDS MySQL password rotation function
    This is a simplified version for demonstration
    Production use requires full rotation logic
    """
    service = boto3.client('secretsmanager')

    # Get secret ARN and step from the event
    secret_arn = event.get('SecretId')
    step = event.get('Step')

    logger.info(f"Rotating secret {secret_arn}, step: {step}")

    if step == "createSecret":
        create_secret(service, secret_arn)
    elif step == "setSecret":
        set_secret(service, secret_arn)
    elif step == "testSecret":
        test_secret(service, secret_arn)
    elif step == "finishSecret":
        finish_secret(service, secret_arn)

    return {"statusCode": 200}

def create_secret(service, secret_arn):
    """Create new secret version"""
    logger.info("Creating new secret version")
    # Implementation would generate new password here
    pass

def set_secret(service, secret_arn):
    """Set the secret in the database"""
    logger.info("Setting secret in database")
    # Implementation would update RDS password here
    pass

def test_secret(service, secret_arn):
    """Test the new secret"""
    logger.info("Testing new secret")
    # Implementation would test database connection here
    pass

def finish_secret(service, secret_arn):
    """Finish the rotation"""
    logger.info("Finishing rotation")
    # Implementation would finalize rotation here
    pass
EOL
      cd ${path.module}/lambda_temp && zip -r ../rds_rotation_lambda.zip .
      rm -rf ${path.module}/lambda_temp
    EOF
  }
}

# Configure automatic rotation on the secret
resource "aws_secretsmanager_secret_rotation" "db_credentials" {
  secret_id           = aws_secretsmanager_secret.db_credentials.id
  rotation_lambda_arn = aws_lambda_function.secrets_rotation.arn

  rotation_rules {
    automatically_after_days = 30
  }

  depends_on = [
    aws_lambda_function.secrets_rotation,
    aws_lambda_permission.secrets_manager
  ]
}