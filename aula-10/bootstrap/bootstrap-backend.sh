#!/usr/bin/env bash
# Bootstrap do backend remoto do Terraform (executar UMA vez, idempotente).
# Cria o bucket S3 do state (versionado, criptografado, sem acesso público) e a
# tabela DynamoDB de lock usados por aula-10/terraform/provider.tf.
#
# Por que AWS CLI e não Terraform? No Learner Lab, o provider AWS 5.x tenta ler
# s3:GetBucketObjectLockConfiguration ao gerenciar aws_s3_bucket, e essa ação é
# negada por uma SCP da organização (AccessDenied "explicit deny in a service
# control policy"). O AWS CLI cria e configura o bucket sem precisar dessa leitura.
set -euo pipefail

REGION="us-east-1"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
BUCKET="technova-tfstate-$ACCOUNT_ID"
TABLE="technova-tf-lock"

if aws s3api head-bucket --bucket "$BUCKET" >/dev/null 2>&1; then
  echo "Bucket $BUCKET já existe"
else
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" >/dev/null
  echo "Bucket $BUCKET criado"
fi

aws s3api put-bucket-versioning --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$BUCKET" \
  --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
echo "Versionamento, criptografia e bloqueio de acesso público aplicados"

if aws dynamodb describe-table --table-name "$TABLE" --region "$REGION" >/dev/null 2>&1; then
  echo "Tabela $TABLE já existe"
else
  aws dynamodb create-table --table-name "$TABLE" --region "$REGION" \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST >/dev/null
  aws dynamodb wait table-exists --table-name "$TABLE" --region "$REGION"
  echo "Tabela $TABLE criada"
fi

echo "Backend pronto: s3://$BUCKET (lock: $TABLE)"
