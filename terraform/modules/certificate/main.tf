variable "name" {
  type = string
}

variable "domain" {
  description = "Домен для TLS-сертификата (Let's Encrypt через Certificate Manager)"
  type        = string
}

resource "yandex_cm_certificate" "this" {
  name    = "${var.name}-cert"
  domains = [var.domain]

  managed {
    challenge_type = "DNS_CNAME"
  }
}

output "certificate_id" {
  value = yandex_cm_certificate.this.id
}

# CNAME-запись, которую нужно добавить у регистратора домена для подтверждения владения
output "dns_challenge" {
  value = try({
    name  = yandex_cm_certificate.this.challenges[0].dns_name
    value = yandex_cm_certificate.this.challenges[0].dns_value
  }, null)
}
