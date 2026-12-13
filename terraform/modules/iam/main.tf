# Отдельный сервисный аккаунт на каждую подсистему, роли — минимально необходимые (Least Privilege).
locals {
  service_accounts = {
    k8s_cluster = "sa-k8s-cluster"
    k8s_nodes   = "sa-k8s-nodes"
    functions   = "sa-functions"
    trigger     = "sa-trigger"
    app         = "sa-app"
    alb_ingress = "sa-alb-ingress"
    storage     = "sa-storage-admin"
  }

  role_bindings = {
    "k8s_cluster-agent"   = { sa = "k8s_cluster", role = "k8s.clusters.agent" }
    "k8s_cluster-vpc"     = { sa = "k8s_cluster", role = "vpc.publicAdmin" }
    "k8s_cluster-lb"      = { sa = "k8s_cluster", role = "load-balancer.admin" }
    "k8s_nodes-registry"  = { sa = "k8s_nodes", role = "container-registry.images.puller" }
    "functions-translate" = { sa = "functions", role = "ai.translate.user" }
    "functions-lockbox"   = { sa = "functions", role = "lockbox.payloadViewer" }
    "functions-vpc"       = { sa = "functions", role = "vpc.user" }
    "functions-storage"   = { sa = "functions", role = "storage.editor" }
    "trigger-invoker"     = { sa = "trigger", role = "functions.functionInvoker" }
    "app-storage"         = { sa = "app", role = "storage.editor" }
    "alb_ingress-alb"     = { sa = "alb_ingress", role = "alb.editor" }
    "alb_ingress-vpc"     = { sa = "alb_ingress", role = "vpc.publicAdmin" }
    "alb_ingress-cert"    = { sa = "alb_ingress", role = "certificate-manager.certificates.downloader" }
    "alb_ingress-compute" = { sa = "alb_ingress", role = "compute.viewer" }
    "storage-admin"       = { sa = "storage", role = "storage.admin" }
  }
}

resource "yandex_iam_service_account" "this" {
  for_each    = local.service_accounts
  name        = "${var.prefix}-${each.value}"
  description = "Managed by Terraform (${each.value})"
}

resource "yandex_resourcemanager_folder_iam_member" "this" {
  for_each  = local.role_bindings
  folder_id = var.folder_id
  role      = each.value.role
  member    = "serviceAccount:${yandex_iam_service_account.this[each.value.sa].id}"
}

# Статические ключи для S3 API (presigned URL в review-service, boto3 в Cloud Function, создание бакетов)
resource "yandex_iam_service_account_static_access_key" "app" {
  service_account_id = yandex_iam_service_account.this["app"].id
  description        = "review-service presigned URLs"
}

resource "yandex_iam_service_account_static_access_key" "functions" {
  service_account_id = yandex_iam_service_account.this["functions"].id
  description        = "translate function S3 access"
}

resource "yandex_iam_service_account_static_access_key" "storage" {
  service_account_id = yandex_iam_service_account.this["storage"].id
  description        = "terraform bucket provisioning"
}
