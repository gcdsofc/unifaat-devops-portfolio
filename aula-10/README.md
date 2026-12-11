# Aula 10 — Terraform Automatizado (GitOps) e CD Pipeline

[![Terraform Plan](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/terraform-plan-aula10.yml/badge.svg)](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/terraform-plan-aula10.yml)
[![Terraform Apply](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/terraform-apply-aula10.yml/badge.svg)](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/terraform-apply-aula10.yml)
[![CD Aula 10](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/cd-aula10.yml/badge.svg)](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/cd-aula10.yml)

Infra da TechNova API gerenciada por PR (plan no PR, apply no merge) e deploy contínuo
da imagem do Amazon ECR numa EC2, com health check.

## Estrutura

```
.github/workflows/
├── terraform-plan-aula10.yml   # PR: fmt + validate + plan -> comentário no PR
├── terraform-apply-aula10.yml  # push main: apply -auto-approve
└── cd-aula10.yml               # lint -> test -> build-push (ECR) -> deploy SSH + health
aula-10/
├── bootstrap/bootstrap-backend.sh  # cria bucket S3 do state + tabela DynamoDB de lock (1x)
├── terraform/                      # provider.tf (backend S3), main.tf, variables.tf, outputs.tf, user_data.sh
├── scripts/deploy.sh               # deploy Recreate (login ECR -> pull -> stop -> rm -> run -> health)
├── technova-api/                   # app + Dockerfile multi-stage
├── docs/runbook-rollback.md
├── gitops-cd-analise.md
├── evidencias/                     # saídas reais: plan, apply, deploy e rollback
└── screenshots/
```

## Infra criada

| Recurso | Detalhe |
|---|---|
| `aws_security_group.api` | 3000 aberto (API), 22 para o deploy via SSH (só chave) |
| `aws_key_pair.deploy` | chave pública em `terraform/keys/` (a privada fica só no secret `EC2_SSH_KEY`) |
| `aws_instance.api` | t3.micro, Amazon Linux 2023, VPC default, `LabInstanceProfile`, IMDSv2, disco criptografado; o `user_data` instala o Docker e sobe a imagem `latest` do ECR |

## Reproduzir

```bash
# 0) credenciais da sessão do Learner Lab no AWS CLI
aws sts get-caller-identity

# 1) backend remoto (uma vez)
bash aula-10/bootstrap/bootstrap-backend.sh

# 2) chave do deploy
ssh-keygen -t ed25519 -N "" -f ~/.ssh/technova-aula10
cp ~/.ssh/technova-aula10.pub aula-10/terraform/keys/

# 3) infraestrutura (no fluxo GitOps isto é feito pelo PR + merge)
cd aula-10/terraform
terraform init && terraform plan && terraform apply
terraform output public_ip
```

### Secrets do repositório (Settings → Secrets and variables → Actions)

| Secret | Valor |
|---|---|
| `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` / `AWS_SESSION_TOKEN` | credenciais da sessão do Learner Lab (atualizar a cada sessão) |
| `EC2_HOST` | `terraform output -raw public_ip` |
| `EC2_SSH_KEY` | conteúdo de `~/.ssh/technova-aula10` (chave privada) |

## Deploy manual / rollback
Ver [`docs/runbook-rollback.md`](docs/runbook-rollback.md).

## Destruir ao final da sessão
```bash
cd aula-10/terraform && terraform destroy
```
