# Архитектура

```mermaid
flowchart TB
  user([Гость / браузер]) -->|HTTPS 443| alb[Application Load Balancer<br/>TLS: Certificate Manager]
  subgraph vpc[VPC]
    subgraph pub[public-subnet: ru-central1-a]
      alb
    end
    subgraph priv[private-subnet: ru-central1-a/b]
      subgraph k8s[Managed Kubernetes — узлы без публичных IP]
        hs[hotel-service]:::svc
        bs[booking-service]:::svc
        rs[review-service]:::svc
      end
      pg[(PostgreSQL<br/>Master + Replica)]
      fn[[Cloud Function<br/>translate_review]]
    end
    nat[NAT Gateway]
  end
  alb -->|NodePort 30000-32767| k8s
  bs -->|REST| hs
  rs -->|REST| bs
  hs & bs & rs -->|5432| pg
  rs -->|PUT reviews/*.json| raw[(raw-uploads)]
  raw -->|trigger| fn
  fn -->|Translate API| tr[Yandex Translate]
  fn -->|INSERT review_translations| pg
  fn --> proc[(processed-data)]
  rs -.presigned GET.-> proc
  k8s --> nat --> internet((Интернет))
  classDef svc fill:#e8f1ff,stroke:#3b6fd4;
```

## Сетевая политика (Security Groups)
| SG | Входящий трафик |
|---|---|
| sg-alb | 80/443 из интернета, health checks ALB |
| sg-k8s-nodes | self (узлы/поды), от мастера, NodePort 30000–32767 **только от sg-alb**, health checks |
| sg-k8s-master | 443/6443 из `master_allowed_cidrs` и приватных подсетей |
| sg-db | 5432 **только** от sg-k8s-nodes и приватных подсетей (Cloud Functions) |

## Service Accounts (Least Privilege)
| SA | Роли |
|---|---|
| sa-terraform (вручную, bootstrap) | редактирование ресурсов проекта |
| sa-k8s-cluster | k8s.clusters.agent, vpc.publicAdmin, load-balancer.admin |
| sa-k8s-nodes | container-registry.images.puller |
| sa-functions | ai.translate.user, lockbox.payloadViewer, vpc.user, storage.editor |
| sa-trigger | functions.functionInvoker |
| sa-app | storage.editor (presigned URL) |
| sa-alb-ingress | alb.editor, vpc.publicAdmin, certificate-manager.certificates.downloader, compute.viewer |
| sa-storage-admin | storage.admin (только создание бакетов Terraform-ом) |

> Улучшение для защиты: сузить `storage.editor` до конкретных бакетов через bucket IAM.

## Поток AI-перевода
1. `POST /api/reviews` → отзыв в БД → JSON в `raw-uploads/reviews/<id>.json`.
2. Триггер запускает функцию → Translate API (авто-определение языка, цели ru/en/kk).
3. Переводы → таблица `review_translations`, файл → `processed-data/translations/<id>.json`.
4. `GET /api/reviews?hotel_id=1&lang=ru` отдаёт отзывы на нужном языке.
