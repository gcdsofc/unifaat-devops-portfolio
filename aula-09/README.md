# Aula 09 — Docker Registry (Amazon ECR) e IA no CI/CD

[![CI Aula 09](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/ci-aula09.yml/badge.svg)](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/ci-aula09.yml)
[![AI Review](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/ai-review.yml/badge.svg)](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/ai-review.yml)

Pipeline que builda e publica a TechNova API no **Amazon ECR** (Learner Lab, `us-east-1`)
e revisa todo Pull Request com um **AI review**, com **quality gate**.

## Estrutura

```
.github/
├── workflows/ai-review.yml      # review do diff em todo PR + quality gate
├── workflows/ci-aula09.yml      # lint/test + build + push ECR (amazon-ecr-login)
└── scripts/ai-review.js         # análise (16 padrões, 3 severidades)
aula-09/
├── ecr-push.sh                  # fluxo principal: cria repo, login, build, push (sha/latest/semver)
├── ecr-lifecycle-policy.json    # expira untagged (1 dia) e mantém 20 imagens
├── ia-cicd-analise.md           # análise crítica
├── evidencias/                  # saídas reais do push, pull/rollback e scan
├── screenshots/
└── technova-api/                # app + Dockerfile multi-stage (não-root, HEALTHCHECK)
```

## Publicar no ECR

Pré-requisito: credenciais da sessão do Learner Lab no AWS CLI (`aws sts get-caller-identity` funcionando).

```bash
cd aula-09
git tag -a v1.0.1 -m "release"   # opcional: gera também as tags 1.0.1, 1.0 e 1
./ecr-push.sh
```

O script é idempotente: cria o repositório `technova-api` (com `scanOnPush`) só se não existir.

## Rollback por tag

```bash
ECR=<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com/technova-api
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin ${ECR%/*}
docker pull $ECR:1.0.0
docker run -d -p 3000:3000 $ECR:1.0.0
```

## AI Review

Dispara em `pull_request` (opened/synchronize/reopened), comenta uma tabela com os
achados e **falha o check se houver CRITICAL**. Para testar localmente:

```bash
git diff main...HEAD > pr.diff
node .github/scripts/ai-review.js pr.diff .
cat ai-review-report.md
```

## Secrets (opcional, para o push via GitHub Actions)

`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`: as credenciais
temporárias da sessão do Lab, que precisam ser atualizadas a cada sessão. Sem eles o
`ci-aula09.yml` faz build e test e apenas avisa que o push foi pulado.
