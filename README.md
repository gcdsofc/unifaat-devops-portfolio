# Portfolio DevOps - UniFAAT 2026-2

[![CI Aula 08](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/ci-aula08.yml/badge.svg)](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/ci-aula08.yml)

**Aluno:** Gabriel Carneiro da Silva  
**RA:** 6325300  
**Disciplina:** DevOps - Centro Universitario UniFAAT  
**Professor:** Alexandre Tavares  
**Semestre:** 2026-2

## Sobre

Repositorio de atividades e projetos da disciplina de DevOps.
Aqui documento minha evolucao desde os fundamentos de Git e Docker ate pipelines completas de CI/CD.

## Estrutura

- `aula-01/` - Fundamentos de Git e Docker
- `aula-02/` - Docker Compose e IA como copiloto DevOps
- `aula-03/` - Terraform e seguranca AWS com IAM
- `aula-04/` - Terraform VPC, networking AWS e EC2 Multi-AZ
- `aula-05/` - RDS PostgreSQL e remote state com S3 + DynamoDB
- `aula-06/` - Modulos Terraform reutilizaveis para VPC, SG, EC2 e RDS
- `aula-08/` - CI com GitHub Actions (lint, testes Jest, Docker build)
- `aula-09/` - Amazon ECR (tags sha/latest/semver, scan, lifecycle) e AI review de PRs com quality gate
- `aula-10/` - Terraform GitOps (plan no PR, apply no merge) e pipeline CD com deploy Recreate na EC2

## Aprendizados

Na Aula 01, comecei pela base de DevOps: versionar codigo com Git e padronizar ambiente com Docker.
O objetivo e sair do caos de arquivos soltos e ambientes diferentes para um fluxo reproduzivel, rastreavel e pronto para evoluir nas proximas aulas.

Na Aula 02, evolui o ambiente para uma aplicacao multi-container com Docker Compose.
A API agora sobe junto com PostgreSQL e Redis em um unico comando, usando rede customizada, volume nomeado, healthchecks e variaveis de ambiente fora do codigo.

Na Aula 03, comecei a trabalhar com Infraestrutura como Codigo usando Terraform.
O foco foi desenhar uma estrutura IAM segura para a TechNova, com users, groups, policies customizadas, service role para EC2 e aplicacao do principio do menor privilegio.

Na Aula 04, evolui a infraestrutura para uma VPC customizada Multi-AZ.
O projeto cria subnets publicas e privadas, Internet Gateway, Route Table publica, Security Groups, Key Pair, EC2 t2.micro com User Data e Instance Profile para a API da TechNova.

Na Aula 05, adicionei a camada de dados com Amazon RDS PostgreSQL e protegi o state do Terraform usando S3 com versionamento, criptografia e DynamoDB para locking.
O foco foi separar dados persistentes da instancia EC2 e evitar perda/corrupcao do `terraform.tfstate`.

Na Aula 06, refatorei a infraestrutura para uma biblioteca de modulos Terraform.
O projeto agora tem modulos reutilizaveis para VPC, Security Group, EC2 e RDS, com ambientes `dev` e `staging` usando a mesma base de codigo e variaveis diferentes.

Na Aula 08, criei um pipeline de CI no GitHub Actions para a TechNova API.
O workflow roda ESLint, testes Jest com coverage (Node 18 e 20) e o build da imagem Docker com smoke test, comentando o resultado nos Pull Requests.

Na Aula 09, passei a publicar a imagem da TechNova API no Amazon ECR com tags rastreaveis (SHA), latest e semver, scan de vulnerabilidades e lifecycle policy.
Tambem criei um AI review que comenta cada Pull Request e bloqueia o merge quando encontra problemas CRITICAL.

Na Aula 10, levei a infraestrutura para o fluxo GitOps: o Terraform roda plan no Pull Request (comentando o resultado) e apply no merge, com state remoto em S3 + DynamoDB.
O pipeline CD faz lint, testes, build e push no ECR e deploy Recreate na EC2 via SSH, com health check e runbook de rollback testado.
