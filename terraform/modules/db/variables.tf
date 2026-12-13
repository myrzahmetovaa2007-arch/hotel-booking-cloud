variable "name" {
  type = string
}

variable "environment" {
  description = "PRESTABLE (dev) или PRODUCTION (prod)"
  type        = string
  default     = "PRESTABLE"
}

variable "network_id" {
  type = string
}

variable "security_group_ids" {
  type = list(string)
}

variable "hosts" {
  description = "Список хостов: первая запись — предпочтительный мастер. Для HA — минимум 2 в разных зонах."
  type        = list(object({ zone = string, subnet_id = string }))
}

variable "pg_version" {
  type    = string
  default = "16"
}

variable "resource_preset" {
  type    = string
  default = "s2.micro"
}

variable "disk_size_gb" {
  type    = number
  default = 10
}

variable "disk_type" {
  type    = string
  default = "network-ssd"
}

variable "db_name" {
  type    = string
  default = "hotel_booking"
}

variable "db_user" {
  type    = string
  default = "app_user"
}

variable "backup_hour" {
  description = "Час начала ежедневного резервного копирования (UTC)"
  type        = number
  default     = 2
}

variable "backup_retain_days" {
  type    = number
  default = 7
}

variable "deletion_protection" {
  type    = bool
  default = false
}
