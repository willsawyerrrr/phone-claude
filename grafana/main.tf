terraform {
  required_version = "~> 1.17"

  cloud {
    organization = "willsawyerrrr-dev"

    workspaces {
      name = "phone-claude-grafana"
    }
  }

  required_providers {
    grafana = {
      source  = "grafana/grafana"
      version = "~> 5.3"
    }
  }
}

# `auth` comes from `GRAFANA_AUTH`.
provider "grafana" {
  url = "https://willsawyerrrrdev.grafana.net"
}

# Every `service.name` Phone Claude sends telemetry as, in namespace `phone-claude`.
# The servers run only while the VM is provisioned; with no data their alerts stay OK.
locals {
  services = {
    "mcp-server"     = "server"
    "voice-pipeline" = "server"
    "ios"            = "native"
  }
}

module "service" {
  source   = "git::https://github.com/willsawyerrrr/platform.git//terraform/modules/grafana-service?ref=main"
  for_each = local.services

  service_namespace = "phone-claude"
  service_name      = each.key
  kind              = each.value
  folder_uid        = "services"
}

module "app" {
  source = "git::https://github.com/willsawyerrrr/platform.git//terraform/modules/grafana-app?ref=main"

  service_namespace = "phone-claude"
  title             = "Phone Claude"
  services          = local.services
  folder_uid        = "services"
}
