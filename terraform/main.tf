terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.25"
    }
  }
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "docker-desktop"
}

# Jenkins deploys the API (k8s/deployment.yaml) into the default namespace.
# Set -var deploy_app=true to also deploy a Terraform-managed copy here.
variable "deploy_app" {
  description = "Also deploy the fraud API from Terraform"
  type        = bool
  default     = false
}

resource "kubernetes_namespace" "fraud_mlops" {
  metadata {
    name = "fraud-detection-mlops"
  }
}

resource "kubernetes_deployment" "fraud_api" {
  count = var.deploy_app ? 1 : 0

  metadata {
    name      = "fraud-detection-api"
    namespace = kubernetes_namespace.fraud_mlops.metadata[0].name
    labels = {
      app = "fraud-detection"
    }
  }

  spec {
    replicas = 3

    selector {
      match_labels = {
        app = "fraud-detection"
      }
    }

    template {
      metadata {
        labels = {
          app = "fraud-detection"
        }
      }

      spec {
        container {
          image             = "fraud-detection-mlops:latest"
          image_pull_policy = "IfNotPresent"
          name              = "fraud-detection-api"

          port {
            container_port = 8000
          }
        }
      }
    }
  }
}
