variable "name" {
  type = string
}

resource "yandex_container_registry" "this" {
  name = "${var.name}-registry"
}

# Храним только последние образы: старые версии удаляются автоматически
resource "yandex_container_registry_lifecycle_policy" "cleanup" {
  name        = "keep-last-10"
  status      = "active"
  registry_id = yandex_container_registry.this.id

  rule {
    description  = "remove old images, keep 10 latest"
    untagged     = false
    tag_regexp   = ".*"
    retained_top = 10
  }
}

output "registry_id" {
  value = yandex_container_registry.this.id
}
