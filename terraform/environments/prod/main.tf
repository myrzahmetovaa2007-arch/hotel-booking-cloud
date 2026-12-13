# PROD: отказоустойчивая конфигурация (региональный мастер, узлы в 2 зонах, БД Master + Replica в 2 зонах).
locals {
  prefix = "hotel-prod"
  zones  = ["ru-central1-a", "ru-central1-b"]
}

module "iam" {
  source    = "../../modules/iam"
  folder_id = var.folder_id
  prefix    = local.prefix
}

module "vpc" {
  source = "../../modules/vpc"
  name   = local.prefix
  public_subnets = {
    "ru-central1-a" = "10.20.1.0/24"
    "ru-central1-b" = "10.20.11.0/24"
  }
  private_subnets = {
    "ru-central1-a" = "10.20.2.0/24"
    "ru-central1-b" = "10.20.3.0/24"
  }
  master_allowed_cidrs = var.master_allowed_cidrs
}

module "registry" {
  source = "../../modules/registry"
  name   = local.prefix
}

module "certificate" {
  source = "../../modules/certificate"
  name   = local.prefix
  domain = var.domain
}

module "k8s" {
  source         = "../../modules/k8s"
  name           = local.prefix
  network_id     = module.vpc.network_id
  subnet_ids     = module.vpc.private_subnet_ids
  master_zones   = local.zones
  node_zones     = local.zones
  nodes_per_zone = 1
  master_sg_id   = module.vpc.k8s_master_sg_id
  nodes_sg_id    = module.vpc.k8s_nodes_sg_id
  cluster_sa_id  = module.iam.sa_ids["k8s_cluster"]
  node_sa_id     = module.iam.sa_ids["k8s_nodes"]
  node_cores     = 2
  node_memory    = 8
  core_fraction  = 100
  preemptible    = false

  depends_on = [module.iam]
}

module "db" {
  source              = "../../modules/db"
  name                = local.prefix
  environment         = "PRODUCTION"
  network_id          = module.vpc.network_id
  security_group_ids  = [module.vpc.db_sg_id]
  deletion_protection = true
  backup_retain_days  = 14
  disk_size_gb        = 20

  # Master + Replica в разных зонах -> автоматический failover
  hosts = [
    { zone = "ru-central1-a", subnet_id = module.vpc.private_subnet_ids["ru-central1-a"] },
    { zone = "ru-central1-b", subnet_id = module.vpc.private_subnet_ids["ru-central1-b"] },
  ]
}

module "storage" {
  source      = "../../modules/storage"
  name_prefix = var.bucket_prefix
  access_key  = module.iam.storage_access_key
  secret_key  = module.iam.storage_secret_key

  depends_on = [module.iam]
}

module "functions" {
  source           = "../../modules/functions"
  name             = local.prefix
  folder_id        = var.folder_id
  network_id       = module.vpc.network_id
  function_sa_id   = module.iam.sa_ids["functions"]
  trigger_sa_id    = module.iam.sa_ids["trigger"]
  zip_path         = "${path.root}/../../../functions/translate_review/build/function.zip"
  raw_bucket       = module.storage.raw_bucket
  processed_bucket = module.storage.processed_bucket
  db_host          = module.db.master_fqdn
  db_name          = module.db.db_name
  db_user          = module.db.db_user
  db_password      = module.db.db_password
  s3_access_key    = module.iam.functions_s3_access_key
  s3_secret_key    = module.iam.functions_s3_secret_key

  depends_on = [module.iam]
}

module "monitoring" {
  source    = "../../modules/monitoring"
  name      = local.prefix
  folder_id = var.folder_id
  widgets   = local.dashboard_widgets
}
