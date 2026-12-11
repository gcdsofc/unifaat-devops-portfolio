#!/bin/bash
# Primeiro boot da EC2: instala Docker e sobe a TechNova API a partir do ECR.
# Os deploys seguintes são feitos pelo pipeline CD (estratégia Recreate via SSH).
set -euxo pipefail
exec > >(tee /var/log/user-data.log) 2>&1

dnf install -y docker
systemctl enable --now docker
usermod -aG docker ec2-user

# Login no ECR com as permissões do LabInstanceProfile (sem senha guardada)
aws ecr get-login-password --region ${region} \
  | docker login --username AWS --password-stdin ${registry}

docker pull ${image_uri}
docker run -d --name technova-api --restart unless-stopped \
  -p ${app_port}:3000 ${image_uri}
