variable "name" {
  type = string
}

variable "public_subnets" {
  description = "zone => CIDR для public-subnet (ALB)"
  type        = map(string)
}

variable "private_subnets" {
  description = "zone => CIDR для private-subnet (узлы K8s, БД, функции)"
  type        = map(string)
}

variable "master_allowed_cidrs" {
  description = "Кому разрешён доступ к API-серверу K8s (kubectl, CI)"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}
