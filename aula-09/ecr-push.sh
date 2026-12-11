#!/usr/bin/env bash
# =============================================================================
# ecr-push.sh — Build e push da TechNova API para o Amazon ECR (TF Aula 09)
#
# Uso (dentro de aula-09/):
#   ./ecr-push.sh
#
# Pré-requisitos: AWS CLI v2 com as credenciais da sessão do Learner Lab
# (incluindo aws_session_token), Docker e Git.
#
# Tags publicadas:
#   sha-XXXXXXX         -> SHA curto do commit (sempre; rastreável)
#   latest              -> conveniência (sempre)
#   1.2.3 / 1.2 / 1     -> semver, somente se HEAD tiver uma git tag v*.*.*
# =============================================================================
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
REPO="${ECR_REPO:-technova-api}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$SCRIPT_DIR/technova-api"

echo "==> Conta AWS (credenciais da sessão do Learner Lab)..."
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGISTRY="$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com"
ECR_URI="$REGISTRY/$REPO"

SHA_TAG="sha-$(git -C "$SCRIPT_DIR" rev-parse --short=7 HEAD)"
TAGS=("$SHA_TAG" "latest")

# Semver a partir da git tag exata do commit (ex.: v1.2.3 -> 1.2.3, 1.2, 1)
GIT_TAG=$(git -C "$SCRIPT_DIR" describe --tags --exact-match --match 'v[0-9]*.[0-9]*.[0-9]*' 2>/dev/null || true)
if [[ "$GIT_TAG" =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
  MAJOR="${BASH_REMATCH[1]}"; MINOR="${BASH_REMATCH[2]}"; PATCH="${BASH_REMATCH[3]}"
  TAGS+=("$MAJOR.$MINOR.$PATCH" "$MAJOR.$MINOR" "$MAJOR")
  echo "==> Git tag $GIT_TAG detectada: publicando também ${MAJOR}.${MINOR}.${PATCH}, ${MAJOR}.${MINOR} e ${MAJOR}"
else
  echo "==> Commit sem git tag v*.*.* — publicando apenas $SHA_TAG e latest"
fi

echo "==> Garantindo o repositório ECR '$REPO' (idempotente)..."
if ! aws ecr describe-repositories --repository-names "$REPO" --region "$REGION" >/dev/null 2>&1; then
  aws ecr create-repository \
    --repository-name "$REPO" \
    --region "$REGION" \
    --image-scanning-configuration scanOnPush=true \
    --image-tag-mutability MUTABLE >/dev/null
  echo "    repositório criado"
else
  echo "    repositório já existe"
fi

# Bônus: lifecycle policy — expira imagens sem tag após 1 dia e mantém só as 20 mais recentes
aws ecr put-lifecycle-policy \
  --repository-name "$REPO" \
  --region "$REGION" \
  --lifecycle-policy-text "$(cat "$SCRIPT_DIR/ecr-lifecycle-policy.json")" >/dev/null
echo "    lifecycle policy aplicada"

echo "==> Login no ECR ($REGISTRY)..."
aws ecr get-login-password --region "$REGION" \
  | docker login --username AWS --password-stdin "$REGISTRY"

echo "==> Build da imagem (multi-stage)..."
docker build --pull --provenance=false --sbom=false -t "$REPO:local" "$APP_DIR"

echo "==> Tag + push..."
for tag in "${TAGS[@]}"; do
  docker tag "$REPO:local" "$ECR_URI:$tag"
  docker push "$ECR_URI:$tag"
done

echo "==> Tags publicadas no ECR:"
aws ecr describe-images --repository-name "$REPO" --region "$REGION" \
  --query "imageDetails[].{Tags: join(', ', imageTags || \`[]\`), Enviado: imagePushedAt, Digest: imageDigest}" --output table

echo
echo "==> Pronto! Imagem publicada:"
for tag in "${TAGS[@]}"; do
  echo "    $ECR_URI:$tag"
done
