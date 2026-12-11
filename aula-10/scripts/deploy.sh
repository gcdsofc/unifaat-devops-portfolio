#!/usr/bin/env bash
# =============================================================================
# deploy.sh — Deploy Recreate da TechNova API na EC2 (executado NA EC2 via SSH)
#
# Uso: deploy.sh <IMAGE_URI> [REGION]
#   ex.: deploy.sh 905418248096.dkr.ecr.us-east-1.amazonaws.com/technova-api:sha-abc1234
#
# Estratégia Recreate: login ECR -> pull -> stop -> rm -> run -> health check.
# O pull acontece ANTES do stop para reduzir o tempo fora do ar (a imagem já
# está local quando o container antigo é parado).
# Usado pelo job "deploy" do .github/workflows/cd-aula10.yml e pelo runbook de rollback.
# =============================================================================
set -euo pipefail

IMAGE_URI="${1:?informe a imagem (REGISTRY/REPO:TAG)}"
REGION="${2:-us-east-1}"
REGISTRY="${IMAGE_URI%%/*}"
NAME="technova-api"
PORT=3000

echo "==> [1/6] Login no ECR ($REGISTRY) — obrigatório antes do pull"
aws ecr get-login-password --region "$REGION" \
  | docker login --username AWS --password-stdin "$REGISTRY"

echo "==> [2/6] Pull da imagem $IMAGE_URI"
docker pull "$IMAGE_URI"

echo "==> [3/6] Stop do container atual (se existir)"
docker stop "$NAME" 2>/dev/null || true

echo "==> [4/6] Remove do container atual (se existir)"
docker rm "$NAME" 2>/dev/null || true

echo "==> [5/6] Run da nova versão"
docker run -d --name "$NAME" --restart unless-stopped \
  -e DEPLOYED_IMAGE="$IMAGE_URI" \
  -p "$PORT:3000" "$IMAGE_URI"

echo "==> [6/6] Health check (até 10 tentativas)"
for i in $(seq 1 10); do
  if curl -fsS "http://localhost:$PORT/health"; then
    echo
    echo "Health check OK na tentativa $i — deploy concluído: $IMAGE_URI"
    docker image prune -f >/dev/null
    exit 0
  fi
  echo "tentativa $i falhou, aguardando 3s..."
  sleep 3
done

echo "ERRO: health check falhou após o deploy de $IMAGE_URI"
docker logs --tail 50 "$NAME" || true
exit 1
