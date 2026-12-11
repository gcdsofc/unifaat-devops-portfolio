# Infraestrutura da TechNova API (Aula 10)
# EC2 na VPC default rodando a imagem do Amazon ECR em Docker.
# Gerenciada via GitOps: plan no PR, apply no merge para a main.

data "aws_caller_identity" "current" {}

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

# Amazon Linux 2023 mais recente (x86_64)
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  registry  = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
  image_uri = "${local.registry}/${var.ecr_repository}:${var.image_tag}"
}

resource "aws_security_group" "api" {
  name        = "${var.project_name}-sg"
  description = "TechNova API: HTTP da API e SSH do deploy"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "TechNova API"
    from_port   = var.app_port
    to_port     = var.app_port
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH (deploy via GitHub Actions, somente chave)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_allowed_cidr]
  }

  egress {
    description = "Saida liberada (pull do ECR, pacotes)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-sg" }
}

resource "aws_key_pair" "deploy" {
  key_name   = "${var.project_name}-deploy"
  public_key = file("${path.module}/${var.ssh_public_key_path}")
}

resource "aws_instance" "api" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.instance_type
  subnet_id                   = data.aws_subnets.default.ids[0]
  vpc_security_group_ids      = [aws_security_group.api.id]
  key_name                    = aws_key_pair.deploy.key_name
  associate_public_ip_address = true

  # Learner Lab: não é possível criar roles IAM; o LabInstanceProfile dá à EC2
  # permissão de leitura no ECR (docker pull sem guardar senha na máquina).
  iam_instance_profile = "LabInstanceProfile"

  user_data = templatefile("${path.module}/user_data.sh", {
    region    = var.aws_region
    registry  = local.registry
    image_uri = local.image_uri
    app_port  = var.app_port
  })
  user_data_replace_on_change = true

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_size = 8
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "${var.project_name}-ec2" }
}
