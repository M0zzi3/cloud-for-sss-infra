# ==============================================================================
# 1. Internet-Facing Application Load Balancer (Multi-AZ Public Subnets)
# ==============================================================================
resource "aws_lb" "app" {
  name                       = "${var.project_prefix}-app-alb"
  internal                   = false
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.alb.id]
  subnets                    = aws_subnet.public[*].id
  drop_invalid_header_fields = true
  enable_deletion_protection = false

  tags = {
    Name = "${var.project_prefix}-app-alb"
  }
}

resource "aws_lb_target_group" "app" {
  name                 = "${var.project_prefix}-app-tg"
  port                 = 80
  protocol             = "HTTP"
  target_type          = "instance"
  vpc_id               = aws_vpc.main.id
  deregistration_delay = 30

  health_check {
    enabled             = true
    path                = "/health"
    protocol            = "HTTP"
    port                = "traffic-port"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = {
    Name = "${var.project_prefix}-app-tg"
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

# ==============================================================================
# 2. Ubuntu 24.04 LTS AMI Lookup & Hardened EC2 Launch Template (IMDSv2 + SSM)
# ==============================================================================
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

resource "aws_launch_template" "app" {
  name_prefix            = "${var.project_prefix}-app-lt-"
  description            = "Hardened Ubuntu 24.04 LTS launch template for private APP EC2 instances (IMDSv2, keyless SSM)"
  image_id               = data.aws_ami.ubuntu.id
  instance_type          = var.app_instance_type
  update_default_version = true

  iam_instance_profile {
    name = aws_iam_instance_profile.ec2_app.name
  }

  vpc_security_group_ids = [aws_security_group.app_ec2.id]

  # Enforce IMDSv2 to protect instance role credentials against SSRF
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Encrypted GP3 root volume (Trivy AVD-AWS-0131 compliant)
  block_device_mappings {
    device_name = "/dev/sda1"

    ebs {
      volume_size           = 20
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  # Minimal User Data: ensure SSM Agent is running; Ansible handles all OS/Nginx/FastAPI config
  user_data = base64encode(<<-EOF
    #!/bin/bash
    set -euo pipefail
    systemctl enable --now snap.amazon-ssm-agent.amazon-ssm-agent.service
  EOF
  )

  tag_specifications {
    resource_type = "instance"

    tags = {
      Name       = "${var.project_prefix}-app-server"
      Role       = "app-server"
      AppVersion = local.app_version
      Project    = var.project_prefix
      ManagedBy  = "terraform"
    }
  }

  tag_specifications {
    resource_type = "volume"

    tags = {
      Name      = "${var.project_prefix}-app-server-root"
      Project   = var.project_prefix
      ManagedBy = "terraform"
    }
  }

  tags = {
    Name = "${var.project_prefix}-app-lt"
  }
}

# ==============================================================================
# 3. Multi-AZ Auto Scaling Group (Private Subnets) & CPU Target Tracking Policy
# ==============================================================================
resource "aws_autoscaling_group" "app" {
  name                      = "${var.project_prefix}-app-asg"
  vpc_zone_identifier       = aws_subnet.private[*].id
  min_size                  = var.asg_min_size
  desired_capacity          = var.asg_desired_capacity
  max_size                  = var.asg_max_size
  target_group_arns         = [aws_lb_target_group.app.arn]
  health_check_type         = var.asg_health_check_type
  health_check_grace_period = 300

  launch_template {
    id      = aws_launch_template.app.id
    version = "$Latest"
  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
  }

  tag {
    key                 = "Name"
    value               = "${var.project_prefix}-app-server"
    propagate_at_launch = true
  }

  tag {
    key                 = "Role"
    value               = "app-server"
    propagate_at_launch = true
  }

  tag {
    key                 = "AppVersion"
    value               = local.app_version
    propagate_at_launch = true
  }

  tag {
    key                 = "Project"
    value               = var.project_prefix
    propagate_at_launch = true
  }

  tag {
    key                 = "ManagedBy"
    value               = "terraform"
    propagate_at_launch = true
  }
}

resource "aws_autoscaling_policy" "cpu_target_tracking" {
  name                   = "${var.project_prefix}-cpu-target-tracking"
  autoscaling_group_name = aws_autoscaling_group.app.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }

    target_value = var.asg_cpu_target_value
  }
}
