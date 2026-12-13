# Приватные бакеты (ACL private). Доступ к файлам — через presigned URL, выдаваемые review-service.
resource "yandex_storage_bucket" "raw" {
  bucket        = "${var.name_prefix}-raw-uploads"
  access_key    = var.access_key
  secret_key    = var.secret_key
  acl           = "private"
  force_destroy = var.force_destroy

  lifecycle_rule {
    id      = "tmp-expire"
    enabled = true
    prefix  = "tmp/"

    expiration {
      days = var.tmp_expire_days
    }
  }

  lifecycle_rule {
    id      = "reviews-to-cold"
    enabled = true
    prefix  = "reviews/"

    transition {
      days          = var.cold_after_days
      storage_class = "COLD"
    }
  }
}

resource "yandex_storage_bucket" "processed" {
  bucket        = "${var.name_prefix}-processed-data"
  access_key    = var.access_key
  secret_key    = var.secret_key
  acl           = "private"
  force_destroy = var.force_destroy

  lifecycle_rule {
    id      = "translations-to-cold"
    enabled = true
    prefix  = "translations/"

    transition {
      days          = var.cold_after_days
      storage_class = "COLD"
    }
  }
}
