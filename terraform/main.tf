# --- Создание двух идентичных ВМ с помощью count ---
resource "yandex_compute_instance" "web" {
  count       = 2
  name        = "web-${count.index + 1}"
  platform_id = "standard-v2"
  zone        = local.zones[count.index]

  resources {
    cores  = 2
    memory = 2
  }

  boot_disk {
    initialize_params {
      image_id = "fd80esghkdgllqnqvf9a"
      size     = 10
    }
  }

  network_interface {
    subnet_id = data.yandex_vpc_subnet.web[count.index].id
    nat       = true
  }

  # Метаданные для установки и запуска Nginx через cloud-init
  metadata = {
    user-data = <<-EOF
#cloud-config
write_files:
  - path: /usr/local/etc/startup.sh
    permissions: "0755"
    content: |
      #!/bin/bash
      apt-get update
      apt-get install -y nginx
      echo "Hello from server: web-${count.index + 1} (index ${count.index})" > /var/www/html/index.html
      systemctl enable nginx
      systemctl start nginx
runcmd:
  - [ "/usr/local/etc/startup.sh" ]
EOF
  }
}

# --- Целевая группа с двумя созданными ВМ ---
resource "yandex_alb_target_group" "web_tg" {
  name = "web-target-group"

  target {
    subnet_id  = data.yandex_vpc_subnet.web[0].id
    ip_address = yandex_compute_instance.web[0].network_interface.0.ip_address
  }

  target {
    subnet_id  = data.yandex_vpc_subnet.web[1].id
    ip_address = yandex_compute_instance.web[1].network_interface.0.ip_address
  }
}

# --- Сетевой балансировщик нагрузки (Application Load Balancer) ---
resource "yandex_alb_load_balancer" "web_alb" {
  name               = "web-load-balancer"
  network_id         = data.yandex_vpc_subnet.subnet.network_id

  allocation_policy {
    location {
      zone_id   = var.yandex_zone # Укажите вашу зону доступности
      subnet_id = "ajc16tiqcjc30o78bb5f"
    }
  }

  # HTTP-обработчик на порту 80
    listener {
    name = "http-listener"
    endpoint {
        address {
        external_ipv4_address {}
        }
        ports = [80]  # ← Правильно: список портов внутри endpoint
    }
    http {
        handler {
        http_router_id = yandex_alb_http_router.web_router.id
        }
    }
    }
}

# HTTP-роутер для балансировщика
resource "yandex_alb_http_router" "web_router" {
  name = "web-http-router"
}

# Бэкенд-группа с проверкой работоспособности
resource "yandex_alb_backend_group" "web_bg" {
  name = "web-backend-group"

  http_backend {
    name             = "web-backend"
    weight           = 1
    port             = 80
    target_group_ids = [yandex_alb_target_group.web_tg.id]

    # HTTP healthcheck на порт 80
    healthcheck {
      timeout             = "10s"
      interval            = "2s"
      healthy_threshold   = 2
      unhealthy_threshold = 2
      http_healthcheck {
        path = "/"
      }
    }
  }
}

# Виртуальный хост, связывающий роутер с бэкенд-группой
resource "yandex_alb_virtual_host" "web_vh" {
  name           = "web-virtual-host"
  http_router_id = yandex_alb_http_router.web_router.id

  route {
    name = "web-route"
    http_route {
      http_route_action {
        backend_group_id = yandex_alb_backend_group.web_bg.id
      }
    }
  }
}

# Получение информации о сети для балансировщика
data "yandex_vpc_subnet" "subnet" {
  subnet_id = "ajc16tiqcjc30o78bb5f"
}


#
data "yandex_vpc_subnet" "web" {
    count = length(local.zones)
    name  = "default-${local.zones[count.index]}"
}