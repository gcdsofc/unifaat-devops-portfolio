# Runbook — Rollback da TechNova API (Aula 10)

**Quando usar:** o deploy terminou mas a versão nova está com erro (health check
falhando, 5xx, regressão funcional) e é preciso voltar rápido para a versão anterior.

**Tempo alvo:** < 5 minutos.

## 0. Pré-requisitos
- Chave SSH do deploy (`~/.ssh/technova-aula10`, a mesma do secret `EC2_SSH_KEY`)
- IP da EC2: `terraform -chdir=aula-10/terraform output -raw public_ip`
- Credenciais da sessão do Learner Lab carregadas no AWS CLI (para listar as tags)

## 1. Descobrir a versão boa anterior
Cada deploy publica `sha-<commit>` no ECR, o que permite voltar para qualquer commit.

```bash
aws ecr describe-images --repository-name technova-api --region us-east-1 \
  --query "sort_by(imageDetails,&imagePushedAt)[-5:].[imagePushedAt, join(', ', imageTags || \`[]\`)]" \
  --output table
```

Escolha a última tag **antes** do deploy com problema (ex.: `sha-55cf83f` ou `1.0.1`).
Na EC2, `docker inspect technova-api --format '{{.Config.Image}}'` mostra a versão atual.

## 2. Executar o rollback (mesmo script do deploy)
O rollback é um deploy Recreate apontando para a tag antiga. **O login no ECR
vem antes do pull**: sem ele, o `docker pull` falha com `no basic auth credentials`.

```bash
EC2=$(terraform -chdir=aula-10/terraform output -raw public_ip)
IMG=905418248096.dkr.ecr.us-east-1.amazonaws.com/technova-api:sha-55cf83f

scp -i ~/.ssh/technova-aula10 aula-10/scripts/deploy.sh ec2-user@$EC2:~/deploy.sh
ssh -i ~/.ssh/technova-aula10 ec2-user@$EC2 "chmod +x ~/deploy.sh && ~/deploy.sh $IMG us-east-1"
```

Internamente o `deploy.sh` faz:
```
aws ecr get-login-password | docker login ...   # 1. login ECR
docker pull $IMG                                  # 2. pull da versão anterior
docker stop technova-api || true                  # 3. stop
docker rm technova-api || true                    # 4. rm
docker run -d --name technova-api -p 3000:3000 $IMG   # 5. run
curl -f http://localhost:3000/health (10 tentativas)  # 6. health check
```

Alternativa pelo GitHub: **Actions → CD Aula 10 → Run workflow** a partir de um commit
anterior (ou `git revert` do commit problemático + push na `main`).

## 3. Validar
```bash
curl -fsS http://$EC2:3000/health
ssh -i ~/.ssh/technova-aula10 ec2-user@$EC2 "docker ps --format '{{.Image}} {{.Status}}'"
```
Critério de sucesso: `{"status":"ok", ...}` e o container com a imagem antiga em `Up ... (healthy)`.

## 4. Depois do rollback
1. Abrir issue com o SHA ruim, sintomas e logs (`docker logs technova-api`).
2. Corrigir via PR (o pipeline CD fará o novo deploy no merge).
3. Não apagar a tag ruim do ECR antes da análise.

## Teste do runbook
Executado em 11/12/2026 (rollback `1.0.1` → `1.0.0` → `1.0.1`); saída em
[`../evidencias/deploy-rollback-output.txt`](../evidencias/deploy-rollback-output.txt).
