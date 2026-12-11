# Respostas — Aula 08: GitHub Actions e CI Pipelines

**Aluno:** Gabriel Carneiro da Silva — **RA:** 6325300

## Questão 1 — O que dispara a execução de um workflow?
**Resposta: b)** Eventos configurados no campo `on:` do YAML, como `push`, `pull_request` ou `workflow_dispatch`.

No `ci-aula08.yml` o pipeline dispara em `push` para `main`, em `pull_request` (ambos filtrados por `paths: aula-08/**`) e manualmente via `workflow_dispatch`.

## Questão 2 — Função do `needs`
**Resposta: c)** Cria dependência entre jobs: o job só executa se os jobs listados em `needs` passarem.

No pipeline: `lint` → `test` (`needs: lint`) → `build` (`needs: test`). Se o ESLint falhar, os testes e o build nem começam (fail fast, economiza minutos de runner).

## Questão 3 — Onde guardar credenciais AWS para o GitHub Actions?
**Resposta: c)** Em GitHub Secrets (Settings → Secrets), referenciadas com `${{ secrets.NAME }}`.

O secret `AWS_REGION` é lido no job `build` via `${{ secrets.AWS_REGION }}`, e o GitHub mascara o valor nos logs (`***`). Nunca commitar `.env` ou chaves no YAML.

## Questão 4 — Para que servem environments com approval gates?
**Resposta: b)** Garantir que deploys para ambientes sensíveis (como produção) exijam aprovação humana antes de executar.

Um job com `environment: production` fica pausado até um revisor aprovar. É útil no CD (aula 10), onde o deploy na EC2 só deveria acontecer após aprovação.
