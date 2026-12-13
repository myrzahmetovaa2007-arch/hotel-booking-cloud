resource "random_password" "db" {
  length           = 24
  special          = true
  override_special = "_-+="
}

resource "yandex_mdb_postgresql_cluster" "this" {
  name                = "${var.name}-pg"
  environment         = var.environment
  network_id          = var.network_id
  security_group_ids  = var.security_group_ids
  deletion_protection = var.deletion_protection

  config {
    version = var.pg_version

    resources {
      resource_preset_id = var.resource_preset
      disk_type_id       = var.disk_type
      disk_size          = var.disk_size_gb
    }

    # Расписание резервного копирования
    backup_window_start {
      hours   = var.backup_hour
      minutes = 0
    }
    backup_retain_period_days = var.backup_retain_days
  }

  # Master + Replica в разных зонах доступности -> автоматический failover
  dynamic "host" {
    for_each = var.hosts
    content {
      zone             = host.value.zone
      subnet_id        = host.value.subnet_id
      assign_public_ip = false
    }
  }
}

resource "yandex_mdb_postgresql_user" "app" {
  cluster_id = yandex_mdb_postgresql_cluster.this.id
  name       = var.db_user
  password   = random_password.db.result
}

resource "yandex_mdb_postgresql_database" "app" {
  cluster_id = yandex_mdb_postgresql_cluster.this.id
  name       = var.db_name
  owner      = yandex_mdb_postgresql_user.app.name
}
