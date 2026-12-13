variable "name_prefix" {
  description = "Глобально уникальный префикс имён бакетов (например, hotel-ivanov-dev)"
  type        = string
}

variable "access_key" {
  type      = string
  sensitive = true
}

variable "secret_key" {
  type      = string
  sensitive = true
}

variable "force_destroy" {
  type    = bool
  default = false
}

variable "cold_after_days" {
  type    = number
  default = 30
}

variable "tmp_expire_days" {
  type    = number
  default = 7
}
