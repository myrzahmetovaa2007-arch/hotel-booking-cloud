#!/usr/bin/env bash
# Одноразовая инициализация (единственное, что делается вне Terraform): sa-terraform, ключи и бакет под tfstate.
# Требуется: yc CLI, выполненный `yc init`. Использование: ./scripts/bootstrap.sh <уникальное-имя-бакета-для-state>
set -euo pipefail
STATE_BUCKET="${1:?укажите имя бакета для terraform state}"
FOLDER_ID="$(yc config get folder-id)"

yc iam service-account create --name sa-terraform || true
SA_ID="$(yc iam service-account get sa-terraform --format json | python3 -c 'import sys,json;print(json.load(sys.stdin)["id"])')"
# Права для Terraform (Least Privilege: только то, что нужно для развёртывания этого проекта)
for role in editor iam.serviceAccounts.admin resource-manager.admin k8s.admin container-registry.admin \
            lockbox.admin storage.admin certificate-manager.admin functions.admin mdb.admin vpc.admin; do
  yc resource-manager folder add-access-binding "$FOLDER_ID" --role "$role" --subject "serviceAccount:$SA_ID" >/dev/null
done
yc iam access-key create --service-account-name sa-terraform --format json > .tf-s3-key.json
yc iam key create --service-account-name sa-terraform --output .tf-sa-key.json
yc storage bucket create --name "$STATE_BUCKET" || true

cat <<MSG

Готово. Дальше:
  export AWS_ACCESS_KEY_ID=\$(python3 -c "import json;print(json.load(open('.tf-s3-key.json'))['access_key']['key_id'])")
  export AWS_SECRET_ACCESS_KEY=\$(python3 -c "import json;print(json.load(open('.tf-s3-key.json'))['secret'])")
  export YC_SERVICE_ACCOUNT_KEY_FILE=\$PWD/.tf-sa-key.json
  export YC_CLOUD_ID=\$(yc config get cloud-id) YC_FOLDER_ID=$FOLDER_ID
  cd terraform/environments/dev && cp backend.hcl.example backend.hcl   # впишите имя бакета: $STATE_BUCKET
Файлы .tf-*.json не коммитить (они в .gitignore).
MSG
