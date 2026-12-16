# ==============================================================================
# 1. Application Load Balancer Security Group (Public HTTP Entry Point)
# ==============================================================================
resource "aws_security_group" "alb" {
  name        = "${var.project_prefix}-alb-sg"
  description = "Public-facing Application Load Balancer security group"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.project_prefix}-alb-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_http_in" {
  security_group_id = aws_security_group.alb.id
  description       = "Allow public HTTP traffic to the ALB"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_app_ec2" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Forward HTTP traffic strictly to private APP EC2 instances"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.app_ec2.id
}

# ==============================================================================
# 2. Private APP EC2 Security Group (Chained to ALB — Zero SSH / Zero Public Ingress)
# ==============================================================================
resource "aws_security_group" "app_ec2" {
  name        = "${var.project_prefix}-app-ec2-sg"
  description = "Private APP EC2 security group allowing HTTP strictly from alb-sg"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.project_prefix}-app-ec2-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "app_ec2_http_from_alb" {
  security_group_id            = aws_security_group.app_ec2.id
  description                  = "Allow HTTP port 80 strictly from the ALB security group"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.alb.id
}

resource "aws_vpc_security_group_egress_rule" "app_ec2_https_out" {
  security_group_id = aws_security_group.app_ec2.id
  description       = "Allow outbound HTTPS for SSM Agent, S3/DynamoDB endpoints, PyPI, and OS updates"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "app_ec2_http_out" {
  security_group_id = aws_security_group.app_ec2.id
  description       = "Allow outbound HTTP for Ubuntu APT package mirrors via NAT Gateway"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}
