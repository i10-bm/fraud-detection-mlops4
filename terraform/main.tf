terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.25"
    }
  }
}

provider "kubernetes" {
  config_path = "~/.kube/config"
}

resource "kubernetes_namespace" "fraud_mlops" {
  metadata {
    name = "fraud-detection-mlops"
  }
}

resource "kubernetes_deployment" "fraud_api" {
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
