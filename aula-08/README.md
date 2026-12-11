# Aula 08 — GitHub Actions e CI Pipelines

[![CI Aula 08 - TechNova API](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/ci-aula08.yml/badge.svg)](https://github.com/gcdsofc/unifaat-devops-portfolio/actions/workflows/ci-aula08.yml)

Pipeline de CI completo para a **TechNova API** (`technova-api/`).

## Estrutura

```
.github/workflows/ci-aula08.yml   # workflow (na raiz do repo, onde o GitHub o executa)
aula-08/
├── README.md
├── RESPOSTAS.md                  # respostas das questões do TA
├── screenshots/                  # evidências do pipeline
└── technova-api/
    ├── .eslintrc.json            # regras: semi, quotes, no-unused-vars, indent...
    ├── Dockerfile
    ├── __tests__/server.test.js  # 9 testes Jest (health + orders)
    ├── package.json              # scripts lint / test (--coverage) / test:ci
    └── server.js
```

> O GitHub só executa workflows em `.github/workflows/` **na raiz** do repositório.
> Por isso o YAML fica na raiz e usa `working-directory: aula-08/technova-api`.

## Pipeline (`ci-aula08.yml`)

```
push main / pull_request / manual
        │
        ▼
  lint (ESLint) ──► test (Jest + coverage, Node 18 e 20) ──► build (docker build + smoke test /health)
                                                                    │
                                                    pr-comment (comenta o resultado no PR)
```

| Requisito | Onde |
|---|---|
| R1 multi-stage com `needs` | jobs `lint` → `test` → `build` |
| R2 ESLint | `technova-api/.eslintrc.json` + `npm run lint` |
| R3 Jest com coverage | `npm run test:ci` (9 testes, `/health` e `/api/orders`); coverage publicado como artefato |
| R4 Docker build | `docker build -t technova-api:${{ github.sha }}` |
| R5 Secret | `AWS_REGION: ${{ secrets.AWS_REGION }}` no job `build` |
| R6 Badge | topo deste README e do README raiz |
| B1 Matrix | Node 18 e 20 |
| B2 Cache | `actions/setup-node` com `cache: npm` |
| B3 PR comment | job `pr-comment` (atualiza o mesmo comentário, não duplica) |
| B4 Concurrency | `concurrency: ci-aula08-${{ github.ref }}` com `cancel-in-progress` |
| B5 Smoke test | container sobe, `curl /health` com retry, container removido em `always()` |

## Rodar localmente

```bash
cd aula-08/technova-api
npm ci
npm run lint
npm test
docker build -t technova-api:local .
docker run -d -p 3000:3000 --name technova technova-api:local
curl http://localhost:3000/health
docker rm -f technova
```

## Secret

Configurar em **Settings → Secrets and variables → Actions → New repository secret**:
`AWS_REGION = us-east-1` (valor fictício para o exercício; o log mostra `***`).
