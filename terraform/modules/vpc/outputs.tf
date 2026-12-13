output "network_id" {
  value = yandex_vpc_network.this.id
}

output "public_subnet_ids" {
  value = { for k, v in yandex_vpc_subnet.public : k => v.id }
}

output "private_subnet_ids" {
  value = { for k, v in yandex_vpc_subnet.private : k => v.id }
}

output "alb_sg_id" {
  value = yandex_vpc_security_group.alb.id
}

output "k8s_master_sg_id" {
  value = yandex_vpc_security_group.k8s_master.id
}

output "k8s_nodes_sg_id" {
  value = yandex_vpc_security_group.k8s_nodes.id
}

output "db_sg_id" {
  value = yandex_vpc_security_group.db.id
}

output "alb_public_ip" {
  value = yandex_vpc_address.alb.external_ipv4_address[0].address
}
