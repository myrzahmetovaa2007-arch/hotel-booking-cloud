variable "name" {
  type = string
}

variable "network_id" {
  type = string
}

variable "subnet_ids" {
  description = "zone => id приватной подсети"
  type        = map(string)
}

variable "master_zones" {
  description = "Одна зона — зональный мастер (dev), несколько — региональный (prod)"
  type        = list(string)
}

variable "node_zones" {
  type = list(string)
}

variable "nodes_per_zone" {
  type    = number
  default = 1
}

variable "master_public_ip" {
  type    = bool
  default = true
}

variable "master_sg_id" {
  type = string
}

variable "nodes_sg_id" {
  type = string
}

variable "cluster_sa_id" {
  type = string
}

variable "node_sa_id" {
  type = string
}

variable "k8s_version" {
  type    = string
  default = "1.30"
}

variable "release_channel" {
  type    = string
  default = "REGULAR"
}

variable "node_cores" {
  type    = number
  default = 2
}

variable "node_memory" {
  type    = number
  default = 4
}

variable "core_fraction" {
  type    = number
  default = 50
}

variable "node_disk_gb" {
  type    = number
  default = 64
}

variable "preemptible" {
  type    = bool
  default = false
}
