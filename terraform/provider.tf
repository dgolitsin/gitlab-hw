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