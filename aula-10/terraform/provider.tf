terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # State remoto (criado por aula-10/bootstrap). Compartilhado entre a máquina
  # local e o GitHub Actions: o plan do PR e o apply do merge enxergam o mesmo state.
  backend "s3" {
    bucket         = "technova-tfstate-905418248096"
    key            = "aula-10/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "technova-tf-lock"
    encrypt        = true
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "technova"
      Aula      = "10"
      ManagedBy = "terraform"
    }
  }
}
