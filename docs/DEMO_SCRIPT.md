# Сценарий защиты (10–12 минут)

## 1. Failover
```bash
kubectl -n hotel-booking get pods -l app=booking-service
kubectl -n hotel-booking delete pod <имя-одного-пода>
kubectl -n hotel-booking get pods -w            # новый под поднимается, сервис отвечает
curl -s https://$DOMAIN/api/bookings | head -c 200   # данные на месте (хранятся в PostgreSQL)
```
Сбой БД (prod): в консоли/CLI выполнить switchover мастера:
`yc managed-postgresql cluster start-failover <cluster-id>` → FQDN `c-<id>.rw...` указывает на новый мастер,
сервисы переподключаются (`pool_pre_ping`), данные целы.

## 2. Нагрузка + HPA
```bash
k6 run -e BASE_URL=https://$DOMAIN loadtest/k6.js        # или: ab -n 5000 -c 50 https://$DOMAIN/api/stress?ms=150
kubectl -n hotel-booking get hpa -w                      # hotel-service: 2 -> 5 реплик при CPU > 60%
```
Параллельно показать дашборд Yandex Monitoring (RPS, CPU узлов, 5xx).

## 3. IaC
```bash
cd terraform/environments/dev
terraform plan                                           # нет изменений
# изменить, например, backup_retain_days / размер node-группы
terraform apply
```

## Бонус: AI
```bash
./loadtest/smoke.sh   # создаёт бронь и отзыв на английском
curl "https://$DOMAIN/api/reviews?hotel_id=1&lang=kk"   # перевод на казахский (через ~несколько секунд)
```
Логи ошибок: Cloud Logging → фильтр `json_payload.level = "ERROR"`; сгенерировать: `curl https://$DOMAIN/api/stress?ms=1`
(для ошибки — `/api/debug/error` соответствующего сервиса).
