# GitOps + CD — Análise (TF Aula 10)

**Aluno:** Gabriel Carneiro da Silva — **RA:** 6325300

## 1. Fluxo GitOps do Terraform: plan no PR, apply no merge

```
dev altera .tf ──► abre PR ──► terraform-plan-aula10.yml
                                 init → fmt -check → validate → plan
                                 └─► comentário no PR com o plan (+ alerta se houver destroy)
                    revisão humana do plan
                    merge na main ──► terraform-apply-aula10.yml
                                        init → apply -auto-approve (mesmo state no S3)
```

- **Por que plan no PR:** o plan é a "prévia" do que vai mudar na AWS. Postado no PR,
  ele vira parte do code review. O revisor vê `3 to add, 0 to destroy` antes de aprovar.
  Se o plan falhar, o check fica vermelho e o PR não deve ser mergeado.
- **Por que apply no merge:** a `main` passa a ser a fonte da verdade da infra.
  Ninguém roda `terraform apply` da própria máquina. Toda mudança tem PR, revisor,
  plan registrado e histórico no Git (auditoria e rollback via `git revert`).
- **State remoto (S3 + DynamoDB lock):** sem ele, o apply do GitHub Actions começaria
  sem state e tentaria recriar tudo. O lock impede dois applies simultâneos. O
  `concurrency: terraform-aula10` (sem cancelar) faz o mesmo no nível do GitHub.

## 2. Autenticação no Learner Lab

| | Learner Lab (o que foi feito) | Produção (ideal) |
|---|---|---|
| Como o GitHub Actions autentica | 3 secrets: `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` (credenciais temporárias da sessão) | **OIDC**: o GitHub emite um token JWT por execução, a AWS confia no provider `token.actions.githubusercontent.com` e o workflow assume uma role IAM |
| Chaves guardadas | Sim (expiram em ~4h; precisam ser atualizadas a cada sessão) | Nenhuma |
| Escopo | Tudo que a sessão do Lab pode | Role com menor privilégio, restrita ao repo/branch (`sub: repo:org/repo:ref:refs/heads/main`) |

**Por que não OIDC aqui:** o Learner Lab não permite criar `aws_iam_openid_connect_provider`
nem `aws_iam_role` (a conta usa a role `voclabs` com SCP restritiva). Por isso não há
`oidc.tf` neste projeto.

Na prática a solução foi:
- `aws-actions/configure-aws-credentials@v4` recebendo as 3 credenciais;
- um step que falha cedo e com mensagem clara se os secrets não estiverem configurados;
- dentro da EC2, nenhuma credencial: o `LabInstanceProfile` dá à máquina permissão para
  `aws ecr get-login-password` (o deploy não leva chave AWS para a instância).

## 3. Estratégia Recreate

`login ECR → pull → stop → rm → run → health check` (script `scripts/deploy.sh`).

| Prós | Contras |
|---|---|
| Simples: um container, um script | **Downtime** entre o `stop` e o novo container responder (~3 s medidos) |
| Sem duas versões rodando juntas (bom para migrações de schema incompatíveis) | Se a versão nova não subir, o serviço fica fora até o rollback |
| Usa só uma EC2 (barato, cabe no Lab) | Não testa a versão nova com tráfego real antes da troca |

Mitigação aplicada: o `docker pull` acontece **antes** do `stop`, então a imagem já
está local quando o container antigo para, e o downtime fica só no tempo de
boot do Node. Nos testes, o health check passou na 2ª tentativa (~3 s).

**Quando usar:** ambientes de dev/staging, ferramentas internas, janelas de manutenção,
ou quando duas versões não podem coexistir. Para produção sem downtime: Blue/Green ou
Canary (próximas aulas).

## 4. Continuous Delivery vs Continuous Deployment

| | Continuous Delivery | Continuous Deployment |
|---|---|---|
| Deploy em produção | **Manual** (alguém aprova/clica) | **Automático** a cada merge |
| Pipeline | Sempre deixa um artefato pronto para produção | Leva o artefato até produção |
| Risco | Menor; um humano decide o momento | Exige testes e monitoramento muito confiáveis |

O `cd-aula10.yml` é **Continuous Deployment**: merge na `main` → lint → test → build
→ push → deploy. O job `deploy` usa `environment: production`, então basta ligar
"Required reviewers" nas configurações do environment para virar **Continuous
Delivery** (o deploy fica aguardando aprovação), sem mudar o YAML.

## 5. Procedimento de rollback

Detalhado em [`docs/runbook-rollback.md`](docs/runbook-rollback.md). Resumo:
1. Listar as tags no ECR e escolher a última versão boa (`sha-XXXXXXX` ou semver).
2. Executar o mesmo `deploy.sh` com essa tag. Ele faz **login no ECR antes do `docker pull`**.
3. Validar `/health` e `docker ps`.

Testado de verdade: `sha-55cf83f` → rollback para `1.0.0` → volta para `1.0.1`, todos
com health check OK ([`evidencias/deploy-rollback-output.txt`](evidencias/deploy-rollback-output.txt)).

## 6. Limitações e o que melhoraria

- **Credenciais do Lab expiram:** os workflows só rodam com secrets atualizados na
  sessão corrente. Em produção: OIDC.
- **SSH aberto (0.0.0.0/0) na porta 22:** necessário porque os runners do GitHub têm IP
  dinâmico. Mitigado com autenticação só por chave, mas o ideal é **SSM Run Command**
  (sem porta 22) ou um runner self-hosted dentro da VPC.
- **Bootstrap do backend via AWS CLI:** no Lab, o provider AWS 5.x precisa de
  `s3:GetBucketObjectLockConfiguration` para gerenciar `aws_s3_bucket`, e essa ação é
  bloqueada por SCP. O bucket/tabela de state são criados por `bootstrap/bootstrap-backend.sh`.
- **Downtime do Recreate** e uma única EC2 sem Auto Scaling/ALB.
- **Sem notificação/observabilidade:** adicionaria aviso no Slack/Discord e
  CloudWatch Logs no container.
- **Melhorias já incluídas:** `terraform fmt -check` no plan; comentário do plan
  atualizado (não duplicado); alerta quando o plan contém destroy/replace; deploy
  rastreável pela tag `sha-<commit>`; `environment: production` para aprovação.
