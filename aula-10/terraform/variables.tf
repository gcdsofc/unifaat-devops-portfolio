variable "aws_region" {
  description = "Região AWS (Learner Lab: sempre us-east-1)"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Prefixo dos recursos"
  type        = string
  default     = "technova-api"
}

variable "instance_type" {
  description = "Tipo da instância EC2"
  type        = string
  default     = "t3.micro"
}

variable "ssh_public_key_path" {
  description = "Caminho da chave pública SSH usada pelo deploy (a privada fica só no GitHub Secret EC2_SSH_KEY)"
  type        = string
  default     = "keys/technova-aula10.pub"
}

variable "ssh_allowed_cidr" {
  description = "CIDR liberado na porta 22. O deploy parte dos runners do GitHub (IPs dinâmicos), por isso o padrão é aberto; a autenticação é só por chave."
  type        = string
  default     = "0.0.0.0/0"
}

variable "app_port" {
  description = "Porta da TechNova API"
  type        = number
  default     = 3000
}

variable "ecr_repository" {
  description = "Repositório ECR da imagem (criado pelo ecr-push.sh / pipeline)"
  type        = string
  default     = "technova-api"
}

variable "image_tag" {
  description = "Tag da imagem usada no primeiro boot (os deploys seguintes são feitos pelo pipeline CD)"
  type        = string
  default     = "latest"
}
