variable "name" {
  type = string
}

variable "network_id" {
  type = string
}

variable "function_sa_id" {
  type = string
}

variable "trigger_sa_id" {
  type = string
}

variable "folder_id" {
  type = string
}

variable "zip_path" {
  description = "Путь к function.zip (собирается scripts/build-function.sh)"
  type        = string
}

variable "raw_bucket" {
  type = string
}

variable "processed_bucket" {
  type = string
}

variable "db_host" {
  type = string
}

variable "db_name" {
  type = string
}

variable "db_user" {
  type = string
}

variable "db_password" {
  type      = string
  sensitive = true
}

variable "s3_access_key" {
  type      = string
  sensitive = true
}

variable "s3_secret_key" {
  type      = string
  sensitive = true
}

variable "target_langs" {
  type    = string
  default = "ru,en,kk"
}
