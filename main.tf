terraform {
  required_version = ">= 1.5.0"
  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "~> 0.250.0"
    }
  }
}

variable "zone" {
  type        = string
  description = "Зона доступности виртуальной машины и подсети"
  default     = "ru-central1-d"
}

variable "ssh_public_key_path" {
  type        = string
  description = "Путь к публичному ключу SSH для пользователя ubuntu"
  default     = "~/.ssh/id_ed25519.pub"
}

locals {
  folder_id = "b1gm2l288u7tam35jn0o"
  zone      = var.zone
  prefix    = "vvot20"
  domain    = "files.${local.prefix}.itiscl.ru"
  pub-key   = pathexpand(var.ssh_public_key_path)
}

provider "yandex" {
  folder_id = local.folder_id
  zone      = local.zone
}

data "yandex_compute_image" "ubuntu" {
  family    = "ubuntu-2404-lts"
  folder_id = "standard-images"
}

data "yandex_dns_zone" "student" {
  folder_id = local.folder_id
  name      = local.prefix
}

resource "yandex_vpc_network" "nextcloud" {
  name = "${local.prefix}-nextcloud-network"
}

resource "yandex_vpc_subnet" "nextcloud" {
  name           = "${local.prefix}-nextcloud-subnet"
  zone           = local.zone
  network_id     = yandex_vpc_network.nextcloud.id
  v4_cidr_blocks = ["10.77.20.0/24"]
}

resource "yandex_vpc_security_group" "nextcloud" {
  name       = "${local.prefix}-nextcloud-sg"
  network_id = yandex_vpc_network.nextcloud.id

  ingress {
    description    = "SSH"
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description    = "HTTP"
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_compute_instance" "nextcloud" {
  name        = "${local.prefix}-nextcloud-vm"
  zone        = local.zone
  platform_id = "standard-v3"

  resources {
    cores         = 4
    memory        = 8
    core_fraction = 100
  }

  scheduling_policy {
    preemptible = true
  }

  boot_disk {
    initialize_params {
      name     = "${local.prefix}-nextcloud-disk"
      image_id = data.yandex_compute_image.ubuntu.id
      type     = "network-ssd"
      size     = 20
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.nextcloud.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.nextcloud.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${trimspace(file(local.pub-key))}"
  }

  # Образ берётся из Marketplace при первом создании ВМ.
  # Обновление семейства образов после создания не должно заменять ВМ.
  lifecycle {
    ignore_changes = [boot_disk[0].initialize_params[0].image_id]
  }
}

resource "yandex_dns_recordset" "nextcloud" {
  zone_id = data.yandex_dns_zone.student.id
  name    = "${local.domain}."
  type    = "A"
  ttl     = 600
  data    = [yandex_compute_instance.nextcloud.network_interface[0].nat_ip_address]
}

output "vm_public_ip" {
  value = yandex_compute_instance.nextcloud.network_interface[0].nat_ip_address
}

output "nextcloud_url" {
  value = "http://${local.domain}/"
}
