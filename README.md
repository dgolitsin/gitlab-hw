# Домашнее задание к занятию "`Отказоустойчивость в облаке`" - `Голицын Дмитрий`


### Инструкция по выполнению домашнего задания

   1. Сделайте `fork` данного репозитория к себе в Github и переименуйте его по названию или номеру занятия, например, https://github.com/имя-вашего-репозитория/git-hw или  https://github.com/имя-вашего-репозитория/7-1-ansible-hw).
   2. Выполните клонирование данного репозитория к себе на ПК с помощью команды `git clone`.
   3. Выполните домашнее задание и заполните у себя локально этот файл README.md:
      - впишите вверху название занятия и вашу фамилию и имя
      - в каждом задании добавьте решение в требуемом виде (текст/код/скриншоты/ссылка)
      - для корректного добавления скриншотов воспользуйтесь [инструкцией "Как вставить скриншот в шаблон с решением](https://github.com/netology-code/sys-pattern-homework/blob/main/screen-instruction.md)
      - при оформлении используйте возможности языка разметки md (коротко об этом можно посмотреть в [инструкции  по MarkDown](https://github.com/netology-code/sys-pattern-homework/blob/main/md-instruction.md))
   4. После завершения работы над домашним заданием сделайте коммит (`git commit -m "comment"`) и отправьте его на Github (`git push origin`);
   5. В личном кабинете прикрепите и отправьте ссылку на решение в виде md-файла в вашем Github.
   6. Любые вопросы по выполнению заданий спрашивайте в разделе “Вопросы по заданию” в личном кабинете.

Желаем успехов в выполнении домашнего задания!

### Дополнительные материалы, которые могут быть полезны для выполнения задания

1. [Руководство по оформлению Markdown файлов](https://gist.github.com/Jekins/2bf2d0638163f1294637#Code)

---

### Задание 1
https://github.com/dgolitsin/gitlab-hw

`main.tf`
```hcl

terraform {
  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = ">= 0.263.0"
    }
  }
  required_version = ">= 1.17.3"
}

provider "yandex" {
  zone                          =   var.yandex_zone
  cloud_id                      =   var.yandex_cloud_id
  folder_id                     =   var.yandex_folder_id
  token                         =   var.yandex_token
}


variable "yandex_zone" {
    type = string
}

variable "yandex_cloud_id" {
    type = string
}

variable "yandex_folder_id" {
    type = string
}

variable "yandex_token" {
    type = string
    sensitive = true
}

locals {
    zones = ["ru-central1-a", "ru-central1-e"]
}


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
```
![целевая группа](./img/target_groups.jpg)
![балансировщик](./img/balancer.jpg)
![Виртуальные машины](./img/VMs.jpg)
![Ответ первой ВМ](./img/web-1.png)
![Ответ второй ВМ](./img/web-2.png)
![Ответ балансировщика](./img/load_balancer.png)


---

### Задание 2

`Приведите ответ в свободной форме........`
![git clone](.\img\task2.jpg)


---

### Задание 3

`Приведите ответ в свободной форме........`

1. `Заполните здесь этапы выполнения, если требуется ....`
2. `Заполните здесь этапы выполнения, если требуется ....`
3. `Заполните здесь этапы выполнения, если требуется ....`
4. `Заполните здесь этапы выполнения, если требуется ....`
5. `Заполните здесь этапы выполнения, если требуется ....`
6.

```
Поле для вставки кода...
....
....
....
....
```

`При необходимости прикрепитe сюда скриншоты
![Название скриншота](ссылка на скриншот)`

### Задание 4

`Приведите ответ в свободной форме........`

1. `Заполните здесь этапы выполнения, если требуется ....`
2. `Заполните здесь этапы выполнения, если требуется ....`
3. `Заполните здесь этапы выполнения, если требуется ....`
4. `Заполните здесь этапы выполнения, если требуется ....`
5. `Заполните здесь этапы выполнения, если требуется ....`
6.

```
Поле для вставки кода...
....
....
....
....
```

`При необходимости прикрепитe сюда скриншоты
![Название скриншота](ссылка на скриншот)`
