output "sa_ids" {
  value = { for k, v in yandex_iam_service_account.this : k => v.id }
}

output "app_s3_access_key" {
  value     = yandex_iam_service_account_static_access_key.app.access_key
  sensitive = true
}

output "app_s3_secret_key" {
  value     = yandex_iam_service_account_static_access_key.app.secret_key
  sensitive = true
}

output "functions_s3_access_key" {
  value     = yandex_iam_service_account_static_access_key.functions.access_key
  sensitive = true
}

output "functions_s3_secret_key" {
  value     = yandex_iam_service_account_static_access_key.functions.secret_key
  sensitive = true
}

output "storage_access_key" {
  value     = yandex_iam_service_account_static_access_key.storage.access_key
  sensitive = true
}

output "storage_secret_key" {
  value     = yandex_iam_service_account_static_access_key.storage.secret_key
  sensitive = true
}

# Выходы зависят от всех привязок ролей: используйте для depends_on в других модулях
output "roles_ready" {
  value = [for k, v in yandex_resourcemanager_folder_iam_member.this : v.id]
}
