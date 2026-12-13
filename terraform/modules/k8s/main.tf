resource "yandex_kubernetes_cluster" "this" {
  name                    = "${var.name}-k8s"
  network_id              = var.network_id
  release_channel         = var.release_channel
  network_policy_provider = "CALICO"
  service_account_id      = var.cluster_sa_id
  node_service_account_id = var.node_sa_id

  master {
    version            = var.k8s_version
    public_ip          = var.master_public_ip
    security_group_ids = [var.master_sg_id]

    dynamic "zonal" {
      for_each = length(var.master_zones) == 1 ? [1] : []
      content {
        zone      = var.master_zones[0]
        subnet_id = var.subnet_ids[var.master_zones[0]]
      }
    }

    dynamic "regional" {
      for_each = length(var.master_zones) > 1 ? [1] : []
      content {
        region = "ru-central1"

        dynamic "location" {
          for_each = var.master_zones
          content {
            zone      = location.value
            subnet_id = var.subnet_ids[location.value]
          }
        }
      }
    }
  }
}

# Рабочие узлы — только в приватных подсетях, без публичных IP (nat = false)
resource "yandex_kubernetes_node_group" "this" {
  for_each   = toset(var.node_zones)
  cluster_id = yandex_kubernetes_cluster.this.id
  name       = "${var.name}-ng-${each.key}"
  version    = var.k8s_version

  instance_template {
    platform_id = "standard-v3"

    resources {
      cores         = var.node_cores
      memory        = var.node_memory
      core_fraction = var.core_fraction
    }

    boot_disk {
      type = "network-ssd"
      size = var.node_disk_gb
    }

    network_interface {
      subnet_ids         = [var.subnet_ids[each.key]]
      nat                = false
      security_group_ids = [var.nodes_sg_id]
    }

    scheduling_policy {
      preemptible = var.preemptible
    }

    container_runtime {
      type = "containerd"
    }
  }

  scale_policy {
    fixed_scale {
      size = var.nodes_per_zone
    }
  }

  allocation_policy {
    location {
      zone = each.key
    }
  }

  maintenance_policy {
    auto_upgrade = true
    auto_repair  = true
  }
}
