# Observability

## Дашборд
Создаётся Terraform (`modules/monitoring`, `environments/*/dashboard.tf`). Проверьте и поправьте запросы
в Metric Explorer: CPU/RAM узлов, RPS (`http_requests_total` из `/metrics`), 5xx, метрики PostgreSQL.
Приложения отдают Prometheus-метрики на `/metrics` каждого сервиса (метки service/method/path/status).

## Алерты (минимум 2) — создаются вручную/через API, в Terraform-провайдере их нет
1. **CPU узла > 80 % в течение 3 минут** — Warning 70 %, Alarm 80 %, окно 3 мин, канал: e-mail.
2. **Доля 5xx > 5 % за 5 минут** — запрос: отношение `http_requests_total{status="5*"}` к общему RPS; Alarm 0.05.
3. (бонус) Pod restarts / реплика БД недоступна.
Скриншоты срабатывания (во время нагрузочного теста) — в отчёт.

## Логи
Приложения пишут JSON в stdout (`level`, `service`, `message`). Установите в кластер Fluent Bit с выводом в Cloud Logging
(Marketplace → «Fluent Bit с плагином для Cloud Logging»). Функция пишет JSON-строки с `level` напрямую.
Демонстрация фильтра: Logging → группа логов → `json_payload.level = "ERROR"`.
