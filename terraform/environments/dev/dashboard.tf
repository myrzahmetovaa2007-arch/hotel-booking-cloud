# ВАЖНО: имена метрик и меток проверьте в Monitoring -> Metric Explorer (они зависят от подключённых источников:
# метрики Compute/Managed K8s/Managed PostgreSQL и Prometheus-метрики приложений http_requests_total).
locals {
  dashboard_widgets = [
    { id = "node-cpu", title = "CPU узлов K8s, %", x = 0, y = 0, w = 12, h = 8,
    query = "\"cpu_usage\"{service=\"compute\", resource_type=\"vm\"}" },
    { id = "node-ram", title = "RAM узлов K8s, %", x = 12, y = 0, w = 12, h = 8,
    query = "\"memory_usage\"{service=\"compute\", resource_type=\"vm\"}" },
    { id = "rps", title = "RPS микросервисов", x = 0, y = 8, w = 12, h = 8,
    query = "series_sum(\"http_requests_total\"{service=\"*\"})" },
    { id = "http-5xx", title = "Ошибки HTTP 5xx", x = 12, y = 8, w = 12, h = 8,
    query = "series_sum(\"http_requests_total\"{status=\"5*\"})" },
    { id = "db-cpu", title = "CPU PostgreSQL", x = 0, y = 16, w = 12, h = 8,
    query = "\"cpu.usage_idle\"{service=\"managed-postgresql\"}" },
    { id = "db-conns", title = "Подключения к PostgreSQL", x = 12, y = 16, w = 12, h = 8,
    query = "\"pg_stat_activity_count\"{service=\"managed-postgresql\"}" },
  ]
}
