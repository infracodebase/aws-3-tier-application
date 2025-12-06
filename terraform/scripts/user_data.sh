#!/bin/bash
# User data script for application servers
# This script runs when EC2 instances are launched

set -e

# Variables passed from Terraform
DB_SECRET_NAME="${db_secret_name}"
AWS_REGION="${aws_region}"
ENVIRONMENT="${environment}"
PROJECT_NAME="${project_name}"

# Log all commands
exec > >(tee /var/log/user-data.log|logger -t user-data -s 2>/dev/console) 2>&1
echo "Starting user data script at $(date)"

# Update system packages
echo "Updating system packages..."
dnf update -y

# Install required packages
echo "Installing required packages..."
dnf install -y \
    docker \
    aws-cli \
    amazon-cloudwatch-agent \
    mysql \
    git \
    htop \
    curl \
    wget \
    unzip

# Start and enable Docker
echo "Starting Docker service..."
systemctl start docker
systemctl enable docker
usermod -a -G docker ec2-user

# Install Docker Compose
echo "Installing Docker Compose..."
curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose
ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose

# Configure CloudWatch agent
echo "Configuring CloudWatch agent..."
cat > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json << EOF
{
    "agent": {
        "metrics_collection_interval": 60,
        "run_as_user": "cwagent"
    },
    "logs": {
        "logs_collected": {
            "files": {
                "collect_list": [
                    {
                        "file_path": "/var/log/user-data.log",
                        "log_group_name": "/aws/ec2/${PROJECT_NAME}-${ENVIRONMENT}",
                        "log_stream_name": "{instance_id}/user-data.log"
                    },
                    {
                        "file_path": "/var/log/application.log",
                        "log_group_name": "/aws/ec2/${PROJECT_NAME}-${ENVIRONMENT}",
                        "log_stream_name": "{instance_id}/application.log"
                    }
                ]
            }
        }
    },
    "metrics": {
        "namespace": "AWS/EC2/Custom",
        "metrics_collected": {
            "cpu": {
                "measurement": [
                    "cpu_usage_idle",
                    "cpu_usage_iowait",
                    "cpu_usage_user",
                    "cpu_usage_system"
                ],
                "metrics_collection_interval": 60,
                "totalcpu": false
            },
            "disk": {
                "measurement": [
                    "used_percent"
                ],
                "metrics_collection_interval": 60,
                "resources": [
                    "*"
                ]
            },
            "diskio": {
                "measurement": [
                    "io_time",
                    "read_bytes",
                    "write_bytes",
                    "reads",
                    "writes"
                ],
                "metrics_collection_interval": 60,
                "resources": [
                    "*"
                ]
            },
            "mem": {
                "measurement": [
                    "mem_used_percent"
                ],
                "metrics_collection_interval": 60
            },
            "netstat": {
                "measurement": [
                    "tcp_established",
                    "tcp_time_wait"
                ],
                "metrics_collection_interval": 60
            },
            "swap": {
                "measurement": [
                    "swap_used_percent"
                ],
                "metrics_collection_interval": 60
            }
        }
    }
}
EOF

# Start CloudWatch agent
systemctl start amazon-cloudwatch-agent
systemctl enable amazon-cloudwatch-agent

# Create application directory
echo "Creating application directory..."
mkdir -p /opt/app
cd /opt/app

# Create a sample application (replace with your actual application deployment)
echo "Creating sample application..."
cat > /opt/app/app.py << 'EOF'
#!/usr/bin/env python3
import json
import os
import boto3
from http.server import HTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse, parse_qs
import mysql.connector
from mysql.connector import Error

class AppHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        parsed_path = urlparse(self.path)

        if parsed_path.path == '/health':
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.end_headers()
            self.wfile.write(json.dumps({"status": "healthy", "service": "three-tier-app"}).encode())

        elif parsed_path.path == '/':
            self.send_response(200)
            self.send_header('Content-type', 'text/html')
            self.end_headers()

            html_content = f"""
            <!DOCTYPE html>
            <html>
            <head>
                <title>Three-Tier Application</title>
                <style>
                    body {{ font-family: Arial, sans-serif; margin: 40px; }}
                    .container {{ max-width: 800px; margin: 0 auto; }}
                    .status {{ padding: 20px; background: #f0f8ff; border-radius: 5px; }}
                    .info {{ margin: 20px 0; padding: 15px; background: #f9f9f9; border-radius: 5px; }}
                </style>
            </head>
            <body>
                <div class="container">
                    <h1>Three-Tier Application</h1>
                    <div class="status">
                        <h2>Application Status</h2>
                        <p><strong>Status:</strong> Running</p>
                        <p><strong>Instance ID:</strong> {self.get_instance_id()}</p>
                        <p><strong>Environment:</strong> {os.getenv('ENVIRONMENT', 'unknown')}</p>
                    </div>
                    <div class="info">
                        <h2>Architecture</h2>
                        <ul>
                            <li>Load Balancer: Application Load Balancer (ALB)</li>
                            <li>Application Tier: Auto Scaling Group with EC2 instances</li>
                            <li>Database Tier: RDS MySQL with read replicas</li>
                        </ul>
                    </div>
                </div>
            </body>
            </html>
            """
            self.wfile.write(html_content.encode())

        else:
            self.send_response(404)
            self.end_headers()

    def get_instance_id(self):
        try:
            import urllib.request
            response = urllib.request.urlopen('http://169.254.169.254/latest/meta-data/instance-id', timeout=2)
            return response.read().decode()
        except:
            return "unknown"

if __name__ == '__main__':
    port = 8080
    server = HTTPServer(('0.0.0.0', port), AppHandler)
    print(f"Starting server on port {port}")
    server.serve_forever()
EOF

# Make the application executable
chmod +x /opt/app/app.py

# Install Python and required packages
echo "Installing Python and packages..."
dnf install -y python3 python3-pip
pip3 install boto3 mysql-connector-python

# Create systemd service for the application
echo "Creating systemd service..."
cat > /etc/systemd/system/three-tier-app.service << EOF
[Unit]
Description=Three Tier Application
After=network.target

[Service]
Type=simple
User=ec2-user
Group=ec2-user
WorkingDirectory=/opt/app
ExecStart=/usr/bin/python3 /opt/app/app.py
Restart=always
RestartSec=10
Environment=ENVIRONMENT=${ENVIRONMENT}
Environment=PROJECT_NAME=${PROJECT_NAME}
Environment=AWS_REGION=${AWS_REGION}
Environment=DB_SECRET_NAME=${DB_SECRET_NAME}

# Logging
StandardOutput=append:/var/log/application.log
StandardError=append:/var/log/application.log

[Install]
WantedBy=multi-user.target
EOF

# Set up log rotation for application logs
cat > /etc/logrotate.d/three-tier-app << EOF
/var/log/application.log {
    daily
    rotate 7
    compress
    delaycompress
    missingok
    notifempty
    copytruncate
}
EOF

# Change ownership of app directory
chown -R ec2-user:ec2-user /opt/app

# Enable and start the application service
systemctl daemon-reload
systemctl enable three-tier-app
systemctl start three-tier-app

# Verify service status
echo "Checking application service status..."
systemctl status three-tier-app --no-pager

echo "User data script completed successfully at $(date)"