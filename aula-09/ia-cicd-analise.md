# IA no CI/CD — Análise (TF Aula 09)

**Aluno:** Gabriel Carneiro da Silva — **RA:** 6325300

## 1. Por que Amazon ECR (e não ghcr.io / Docker Hub)

| Critério | Amazon ECR | ghcr.io | Docker Hub |
|---|---|---|---|
| Onde a infra roda | Mesma conta/região AWS da EC2/ECS da TechNova | GitHub | Docker Inc. |
| Autenticação na EC2 | IAM (LabInstanceProfile), sem senha | PAT do GitHub | usuário/senha ou token |
| Latência/egress no pull | Mesma região (`us-east-1`), sem tráfego de internet | Internet | Internet |
| Scan de vulnerabilidades | Nativo (`scanOnPush`) | Dependabot/externo | Pago / Scout |
| Lifecycle policy | Nativa | Manual | Limitada |
| Rate limit de pull | Não | Não | Sim (contas free) |

A escolha é o ECR porque a TechNova já roda na AWS. A EC2 baixa imagens usando o
próprio papel IAM (sem guardar senha de registry), o tráfego fica dentro da
região e scan e retenção vêm prontos.

### Restrições do Learner Lab que moldaram a solução
- **Credenciais temporárias** (`ASIA...` + `aws_session_token`) que expiram a cada
  sessão (~4h). Por isso o fluxo principal é o script local `ecr-push.sh`, que
  usa as credenciais já carregadas no AWS CLI.
- **Não é possível criar usuário/role IAM nem OIDC provider.** O GitHub Actions
  (`ci-aula09.yml`) só consegue autenticar se as 3 credenciais de sessão forem
  colocadas como secrets e atualizadas a cada sessão. Sem os secrets, o workflow
  faz build e test e apenas avisa que o push foi pulado, sem quebrar o pipeline.
- Região fixa `us-east-1`.

## 2. Estratégia de tagging

| Tag | Quando | Para quê |
|---|---|---|
| `sha-XXXXXXX` | Sempre | **Rastreabilidade**: liga a imagem ao commit exato. Base do rollback preciso. |
| `latest` | Sempre | Conveniência (ambiente de teste, `docker run` rápido). **Nunca** usado em deploy de produção, porque é mutável. |
| `1.0.1`, `1.0`, `1` | Só quando o commit tem uma git tag `vX.Y.Z` | **Versão semântica** para humanos: `1.0` recebe patches, `1` recebe minors. |

O semver sai da git tag (`git describe --tags --exact-match`), então a versão é
decidida no Git, e não no script. Na prática:
- `v1.0.0` foi publicada e o **scan do ECR achou 4 CRITICAL e 27 HIGH** (openssl,
  zlib, musl e busybox do Alpine base).
- Foi adicionado `apk upgrade` + `docker build --pull` e criada a `v1.0.1`, com
  **0 achados** no scan.
- A tag `1.0.0` continua apontando para a imagem antiga, o que permitiu testar o
  **rollback por tag** (`docker pull ...:1.0.0`, container sobe e `/health` responde).
  Evidência em [`evidencias/ecr-pull-rollback-scan.txt`](evidencias/ecr-pull-rollback-scan.txt).

A lifecycle policy expira imagens sem tag após 1 dia e mantém só as 20 mais recentes.

## 3. Padrões que o AI review verifica

Script: [`.github/scripts/ai-review.js`](../.github/scripts/ai-review.js). São analisadas
**apenas as linhas adicionadas** no diff do PR.

| Severidade | Padrões (16 no total) |
|---|---|
| 🔴 CRITICAL | AWS Access Key (`AKIA`/`ASIA`), chave privada, segredo/senha hardcoded (`DB_PASSWORD = "..."`, `apiKey: '...'`), `eval()`, `new Function()`, SQL injection (query montada com `+` ou `${}`), command injection (`exec` com string dinâmica) |
| 🟡 WARNING | `catch` vazio, TLS desativado (`rejectUnauthorized: false`), `debugger`, URL externa `http://`, CORS `origin: '*'` |
| 🔵 INFO | `console.log`, `TODO/FIXME`, `var`, `==`/`!=` |

O comentário no PR traz uma tabela por severidade e outra com
arquivo:linha, problema e sugestão. Nos pushes seguintes ao PR o mesmo
comentário é **atualizado** (marcador HTML), sem duplicar.

## 4. Prompt / lógica da análise

O Learner Lab não libera o Amazon Bedrock para o GitHub Actions (não há como criar
role/OIDC, e as credenciais expiram). Por isso a análise é **baseada em regras**:
cada regra é `{ id, severidade, categoria, regex, mensagem, sugestao }`.

Lógica:
1. `git diff origin/main...HEAD` gera o diff do PR.
2. O parser percorre o diff e guarda arquivo, número da linha nova e conteúdo das linhas `+`.
3. São ignorados `.md`, `package-lock.json` e o próprio script (que contém os padrões).
4. Cada linha é testada contra as regras e os achados são ordenados por severidade.
5. O script gera `ai-review-report.md` (comentário) e `ai-review-result.json` (contagem).

Se houvesse um LLM disponível, o prompt seria este, com o diff anexado e
temperatura baixa:

> "Você é um revisor de código sênior focado em segurança. Analise SOMENTE as linhas
> adicionadas deste diff. Para cada problema retorne JSON
> `{severidade: CRITICAL|WARNING|INFO, arquivo, linha, problema, sugestao}`.
> CRITICAL = vulnerabilidade explorável ou segredo exposto. Não invente problemas;
> se não houver, retorne lista vazia."

A saída em JSON alimentaria o mesmo gate.

### Quality gate (lógica de decisão)
```
critical = contagem de achados CRITICAL
se critical > 0  -> exit 1  -> check vermelho -> PR bloqueado (com branch protection "required check")
senão            -> exit 0  -> PR liberado (WARNING/INFO só aparecem no comentário)
```
Só bloqueia o que é **objetivamente perigoso** (segredo, execução arbitrária, injeção).
Estilo e boas práticas apenas informam, para não gerar "fadiga de alerta" e
fazer o time ignorar o bot.

## 5. Quando confiar na IA e quando exigir review humano

| Confiar no automático | Exigir humano |
|---|---|
| Padrões mecânicos: segredo no código, `eval`, `console.log`, `var` | Lógica de negócio (regra de desconto, cálculo de pedido) |
| Bloquear o óbvio antes de gastar tempo de revisor | Arquitetura, design de API, nomes |
| Checks repetitivos em todo PR | Autenticação/autorização e criptografia |
| | Qualquer achado CRITICAL que o autor conteste (pode ser falso positivo) |

O bot funciona como **primeiro filtro**, não como aprovador: o merge continua
exigindo revisão humana.

## 6. Limitações identificadas

- **Falsos positivos:** `const token = 'abcd'` num teste é marcado como segredo; a
  regra `==` pode casar dentro de strings; `SELECT` em texto de log pode parecer SQL.
  **Caso real:** no PR #5 (aula 10) o gate bloqueou `http_tokens = "required"` (IMDSv2
  no Terraform) como "segredo hardcoded". A regra foi ajustada para exigir que a
  palavra-chave **termine** o identificador (`\b`): `DB_PASSWORD = "..."` continua
  detectado e `http_tokens` não. Isso mostra por que CRITICAL contestado precisa de olho humano.
- **Falsos negativos:** a análise é linha a linha. Um segredo montado em duas
  linhas (`const a = 'AKIA'; const b = a + '...'`) ou uma injeção com a query
  construída em outra função não é detectada.
- **Sem contexto:** o script não sabe se a entrada já foi validada antes. Um LLM
  ou uma ferramenta SAST (Semgrep/CodeQL) com análise de fluxo de dados reduziria isso.
- **Credenciais do Lab:** o push pelo GitHub Actions depende de atualizar 3
  secrets a cada sessão. Em produção seria OIDC + role IAM, sem chaves.
- **Scan do ECR:** só funciona para imagens de manifesto único (foi preciso
  `--provenance=false`, porque o Docker Desktop gera um índice OCI com atestados,
  que o scan básico rejeita com `UnsupportedImageTypeException`).
