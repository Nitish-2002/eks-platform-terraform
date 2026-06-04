locals {
  name_prefix = "${var.project_name}-${terraform.workspace}"
}

# ─── AMI ──────────────────────────────────────────────────────────────────────
# Always fetch the latest Ubuntu 24.04 LTS — never hardcode an AMI ID

data "aws_ami" "ubuntu_24_04" {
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
    name   = "architecture"
    values = ["x86_64"]
  }
}

# ─── Security Group ───────────────────────────────────────────────────────────
# No inbound rules — SSM works over outbound HTTPS, no port 22 needed

resource "aws_security_group" "jumphost_sg" {
  name        = "${local.name_prefix}-jumphost-sg"
  description = "Jump host - SSM only, no inbound rules"
  vpc_id      = var.vpc_id

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.name_prefix}-jumphost-sg"
  }
}

# ─── IAM Role ─────────────────────────────────────────────────────────────────

resource "aws_iam_role" "jumphost_role" {
  name = "${local.name_prefix}-jumphost-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = {
    Name = "${local.name_prefix}-jumphost-role"
  }
}

resource "aws_iam_role_policy_attachment" "ssm_policy_attachment" {
  role       = aws_iam_role.jumphost_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "jumphost_profile" {
  name = "${local.name_prefix}-jumphost-profile"
  role = aws_iam_role.jumphost_role.name

  tags = {
    Name = "${local.name_prefix}-jumphost-profile"
  }
}

# ─── EC2 Instance ─────────────────────────────────────────────────────────────

resource "aws_instance" "jumphost_instance" {
  ami                         = data.aws_ami.ubuntu_24_04.id
  instance_type               = var.instance_type
  subnet_id                   = var.public_subnet_id
  iam_instance_profile        = aws_iam_instance_profile.jumphost_profile.name
  vpc_security_group_ids      = [aws_security_group.jumphost_sg.id]
  associate_public_ip_address = true

  # No key_name — access exclusively via SSM Session Manager

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    delete_on_termination = true
    encrypted             = true
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 enforced
    http_put_response_hop_limit = 1
  }

  tags = {
    Name = "${local.name_prefix}-jumphost"
  }
}
