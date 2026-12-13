resource "yandex_vpc_network" "this" {
  name = "${var.name}-vpc"
}

# --- NAT Gateway: выход приватных ресурсов в интернет без публичных IP ---
resource "yandex_vpc_gateway" "nat" {
  name = "${var.name}-nat"
  shared_egress_gateway {}
}

resource "yandex_vpc_route_table" "private" {
  name       = "${var.name}-private-rt"
  network_id = yandex_vpc_network.this.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat.id
  }
}

resource "yandex_vpc_subnet" "public" {
  for_each       = var.public_subnets
  name           = "${var.name}-public-subnet-${each.key}"
  zone           = each.key
  network_id     = yandex_vpc_network.this.id
  v4_cidr_blocks = [each.value]
}

resource "yandex_vpc_subnet" "private" {
  for_each       = var.private_subnets
  name           = "${var.name}-private-subnet-${each.key}"
  zone           = each.key
  network_id     = yandex_vpc_network.this.id
  v4_cidr_blocks = [each.value]
  route_table_id = yandex_vpc_route_table.private.id
}

# Зарезервированный публичный IP для балансировщика
resource "yandex_vpc_address" "alb" {
  name = "${var.name}-alb-ip"

  external_ipv4_address {
    zone_id = keys(var.public_subnets)[0]
  }
}

locals {
  private_cidrs = values(var.private_subnets)
}

# ================= Security Groups =================
# 1) Балансировщик: только 80/443 из интернета
resource "yandex_vpc_security_group" "alb" {
  name       = "${var.name}-sg-alb"
  network_id = yandex_vpc_network.this.id

  ingress {
    protocol       = "TCP"
    description    = "HTTP"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    protocol       = "TCP"
    description    = "HTTPS"
    port           = 443
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    protocol          = "ANY"
    description       = "ALB health checks"
    predefined_target = "loadbalancer_healthchecks"
  }

  egress {
    protocol       = "ANY"
    description    = "to backends"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# 2) Мастер K8s
resource "yandex_vpc_security_group" "k8s_master" {
  name       = "${var.name}-sg-k8s-master"
  network_id = yandex_vpc_network.this.id

  ingress {
    protocol       = "TCP"
    description    = "kube-apiserver (kubectl, CI)"
    port           = 443
    v4_cidr_blocks = distinct(concat(var.master_allowed_cidrs, local.private_cidrs))
  }

  ingress {
    protocol       = "TCP"
    description    = "kube-apiserver 6443"
    port           = 6443
    v4_cidr_blocks = distinct(concat(var.master_allowed_cidrs, local.private_cidrs))
  }

  ingress {
    protocol          = "ANY"
    description       = "health checks"
    predefined_target = "loadbalancer_healthchecks"
  }

  egress {
    protocol       = "ANY"
    description    = "master to nodes"
    v4_cidr_blocks = local.private_cidrs
  }
}

# 3) Рабочие узлы K8s: трафик только от ALB, мастера и внутри кластера
resource "yandex_vpc_security_group" "k8s_nodes" {
  name       = "${var.name}-sg-k8s-nodes"
  network_id = yandex_vpc_network.this.id

  ingress {
    protocol          = "ANY"
    description       = "intra-cluster (node <-> node, pods)"
    predefined_target = "self_security_group"
  }

  ingress {
    protocol          = "ANY"
    description       = "master -> nodes"
    security_group_id = yandex_vpc_security_group.k8s_master.id
  }

  ingress {
    protocol          = "TCP"
    description       = "ALB -> NodePort"
    from_port         = 30000
    to_port           = 32767
    security_group_id = yandex_vpc_security_group.alb.id
  }

  ingress {
    protocol          = "ANY"
    description       = "health checks"
    predefined_target = "loadbalancer_healthchecks"
  }

  egress {
    protocol       = "ANY"
    description    = "egress via NAT Gateway"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# 4) База данных: 5432 только из подсетей K8s и Cloud Functions (приватные подсети)
resource "yandex_vpc_security_group" "db" {
  name       = "${var.name}-sg-db"
  network_id = yandex_vpc_network.this.id

  ingress {
    protocol          = "TCP"
    description       = "PostgreSQL from K8s nodes"
    port              = 5432
    security_group_id = yandex_vpc_security_group.k8s_nodes.id
  }

  ingress {
    protocol       = "TCP"
    description    = "PostgreSQL from Cloud Functions (private subnets)"
    port           = 5432
    v4_cidr_blocks = local.private_cidrs
  }
}
