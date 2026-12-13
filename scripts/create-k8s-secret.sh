#!/usr/bin/env bash
# Создаёт Secret app-secrets из terraform output (пароли в git не хранятся).
# Использование: ./scripts/create-k8s-secret.sh dev|prod
set -euo pipefail
ENV="${1:?dev|prod}"
cd "$(dirname "$0")/../terraform/environments/$ENV"
kubectl create namespace hotel-booking --dry-run=client -o yaml | kubectl apply -f -
kubectl -n hotel-booking create secret generic app-secrets \
  --from-literal=DB_PASSWORD="$(terraform output -raw db_password)" \
  --from-literal=S3_ACCESS_KEY="$(terraform output -raw app_s3_access_key)" \
  --from-literal=S3_SECRET_KEY="$(terraform output -raw app_s3_secret_key)" \
  --dry-run=client -o yaml | kubectl apply -f -
echo "Secret app-secrets обновлён"
