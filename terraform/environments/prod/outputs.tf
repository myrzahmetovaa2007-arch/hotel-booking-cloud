output "registry_id" {
  value = module.registry.registry_id
}

output "k8s_cluster_id" {
  value = module.k8s.cluster_id
}

output "db_host" {
  value = module.db.master_fqdn
}

output "db_password" {
  value     = module.db.db_password
  sensitive = true
}

output "raw_bucket" {
  value = module.storage.raw_bucket
}

output "processed_bucket" {
  value = module.storage.processed_bucket
}

output "app_s3_access_key" {
  value     = module.iam.app_s3_access_key
  sensitive = true
}

output "app_s3_secret_key" {
  value     = module.iam.app_s3_secret_key
  sensitive = true
}

output "public_subnet_ids_csv" {
  value = join(",", values(module.vpc.public_subnet_ids))
}

output "alb_sg_id" {
  value = module.vpc.alb_sg_id
}

output "alb_public_ip" {
  value = module.vpc.alb_public_ip
}

output "certificate_id" {
  value = module.certificate.certificate_id
}

output "dns_challenge" {
  description = "CNAME для подтверждения домена у регистратора"
  value       = module.certificate.dns_challenge
}

output "function_id" {
  value = module.functions.function_id
}

output "dashboard_id" {
  value = module.monitoring.dashboard_id
}
