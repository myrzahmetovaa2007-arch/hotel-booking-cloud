#!/usr/bin/env bash
# Ручной деплой (то же делает CI): ./scripts/deploy.sh dev|prod <image-tag>
set -euo pipefail
ENV="${1:?dev|prod}"; TAG="${2:-latest}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF="$ROOT/terraform/environments/$ENV"
REGISTRY_ID="$(terraform -chdir="$TF" output -raw registry_id)"

# подставляем реальные значения из Terraform в ConfigMap
TMP="$(mktemp -d)"; cp -r "$ROOT/k8s/." "$TMP/"
sed -i "s|REPLACE_WITH_DB_FQDN|$(terraform -chdir="$TF" output -raw db_host)|; \
        s|REPLACE_WITH_RAW_BUCKET|$(terraform -chdir="$TF" output -raw raw_bucket)|; \
        s|REPLACE_WITH_PROCESSED_BUCKET|$(terraform -chdir="$TF" output -raw processed_bucket)|" "$TMP/configmap.yaml"
(cd "$TMP" && for s in hotel-service booking-service review-service web; do
  kustomize edit set image "cr.yandex/REGISTRY_ID/$s=cr.yandex/$REGISTRY_ID/$s:$TAG"
done)
kubectl apply -k "$TMP"

# Ingress (ALB + TLS)
export INGRESS_SUBNET_IDS="$(terraform -chdir="$TF" output -raw public_subnet_ids_csv)"
export ALB_SG_ID="$(terraform -chdir="$TF" output -raw alb_sg_id)"
export ALB_PUBLIC_IP="$(terraform -chdir="$TF" output -raw alb_public_ip)"
export CERT_ID="$(terraform -chdir="$TF" output -raw certificate_id)"
export DOMAIN="${DOMAIN:?export DOMAIN=your.domain}"
envsubst < "$ROOT/k8s/ingress/ingress.tpl.yaml" | kubectl apply -f -

for s in hotel-service booking-service review-service web; do
  kubectl -n hotel-booking rollout status "deployment/$s" --timeout=180s
done
