variable "name" {
  type = string
}

variable "folder_id" {
  type = string
}

variable "widgets" {
  description = "Графики дашборда. query — запрос на языке Yandex Monitoring (проверьте имена метрик в Metric Explorer)."
  type = list(object({
    id    = string
    title = string
    query = string
    x     = number
    y     = number
    w     = number
    h     = number
  }))
}

resource "yandex_monitoring_dashboard" "this" {
  name        = "${var.name}-overview"
  title       = "Hotel Booking — ${var.name}"
  description = "CPU/RAM узлов K8s, RPS, ошибки 5xx, метрики БД (Terraform)"

  dynamic "widgets" {
    for_each = var.widgets
    content {
      position {
        x = widgets.value.x
        y = widgets.value.y
        w = widgets.value.w
        h = widgets.value.h
      }

      chart {
        chart_id = widgets.value.id
        title    = widgets.value.title

        queries {
          target {
            query = widgets.value.query
          }
        }

        visualization_settings {
          type = "VISUALIZATION_TYPE_LINE"
        }
      }
    }
  }
}

output "dashboard_id" {
  value = yandex_monitoring_dashboard.this.id
}
