output "cluster_id" {
  value = yandex_mdb_postgresql_cluster.this.id
}

# FQDN вида c-<id>.rw... всегда указывает на текущий мастер (переживает failover)
output "master_fqdn" {
  value = "c-${yandex_mdb_postgresql_cluster.this.id}.rw.mdb.yandexcloud.net"
}

output "db_name" {
  value = yandex_mdb_postgresql_database.app.name
}

output "db_user" {
  value = yandex_mdb_postgresql_user.app.name
}

output "db_password" {
  value     = random_password.db.result
  sensitive = true
}
