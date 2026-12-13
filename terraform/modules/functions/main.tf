# Секреты функции хранятся в Lockbox и подставляются как переменные окружения
resource "yandex_lockbox_secret" "fn" {
  name = "${var.name}-function-secrets"
}

resource "yandex_lockbox_secret_version" "fn" {
  secret_id = yandex_lockbox_secret.fn.id

  entries {
    key        = "DB_PASSWORD"
    text_value = var.db_password
  }

  entries {
    key        = "S3_ACCESS_KEY"
    text_value = var.s3_access_key
  }

  entries {
    key        = "S3_SECRET_KEY"
    text_value = var.s3_secret_key
  }
}

resource "yandex_function" "translate" {
  name               = "${var.name}-translate-review"
  description        = "Переводит отзывы гостей через Yandex Translate API и сохраняет в PostgreSQL"
  user_hash          = filemd5(var.zip_path)
  runtime            = "python311"
  entrypoint         = "index.handler"
  memory             = 256
  execution_timeout  = "60"
  service_account_id = var.function_sa_id

  environment = {
    FOLDER_ID        = var.folder_id
    DB_HOST          = var.db_host
    DB_PORT          = "5432"
    DB_NAME          = var.db_name
    DB_USER          = var.db_user
    PROCESSED_BUCKET = var.processed_bucket
    TARGET_LANGS     = var.target_langs
    S3_ENDPOINT      = "https://storage.yandexcloud.net"
  }

  dynamic "secrets" {
    for_each = ["DB_PASSWORD", "S3_ACCESS_KEY", "S3_SECRET_KEY"]
    content {
      id                   = yandex_lockbox_secret.fn.id
      version_id           = yandex_lockbox_secret_version.fn.id
      key                  = secrets.value
      environment_variable = secrets.value
    }
  }

  # Доступ к приватной БД: функция подключается к сети VPC
  connectivity {
    network_id = var.network_id
  }

  content {
    zip_filename = var.zip_path
  }
}

# Событийная архитектура: загрузка JSON в raw-uploads/reviews/ -> запуск функции
resource "yandex_function_trigger" "on_review_upload" {
  name = "${var.name}-on-review-upload"

  function {
    id                 = yandex_function.translate.id
    service_account_id = var.trigger_sa_id
  }

  object_storage {
    bucket_id = var.raw_bucket
    prefix    = "reviews/"
    suffix    = ".json"
    create    = true
  }
}
