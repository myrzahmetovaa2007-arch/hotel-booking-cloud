output "raw_bucket" {
  value = yandex_storage_bucket.raw.bucket
}

output "processed_bucket" {
  value = yandex_storage_bucket.processed.bucket
}
