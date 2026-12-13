variable "cloud_id" {
  type = string
}

variable "folder_id" {
  type = string
}

variable "domain" {
  description = "Домен для HTTPS (например, hotels.example.kz)"
  type        = string
}

variable "bucket_prefix" {
  description = "Глобально уникальный префикс бакетов (например, hotel-team11)"
  type        = string
}

variable "master_allowed_cidrs" {
  description = "CIDR, которым разрешён доступ к kube-apiserver"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}
