# Monitoring stack: Prometheus scrapes every fraud-detection pod,
# Grafana shows the metrics on a provisioned dashboard.
# Both run in the fraud-detection-mlops namespace created in main.tf.

locals {
  ns = kubernetes_namespace.fraud_mlops.metadata[0].name
}

# ---------- Prometheus ----------

resource "kubernetes_service_account" "prometheus" {
  metadata {
    name      = "prometheus"
    namespace = local.ns
  }
}

# Prometheus needs to list pods to discover the API replicas.
resource "kubernetes_cluster_role" "prometheus" {
  metadata {
    name = "fraud-prometheus"
  }
  rule {
    api_groups = [""]
    resources  = ["pods", "services", "endpoints"]
    verbs      = ["get", "list", "watch"]
  }
}

resource "kubernetes_cluster_role_binding" "prometheus" {
  metadata {
    name = "fraud-prometheus"
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role.prometheus.metadata[0].name
  }
  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account.prometheus.metadata[0].name
    namespace = local.ns
  }
}

resource "kubernetes_config_map" "prometheus" {
  metadata {
    name      = "prometheus-config"
    namespace = local.ns
  }
  data = {
    "prometheus.yml" = file("${path.module}/../monitoring/prometheus.yml")
  }
}

resource "kubernetes_deployment" "prometheus" {
  metadata {
    name      = "prometheus"
    namespace = local.ns
    labels    = { app = "prometheus" }
  }
  spec {
    replicas = 1
    selector {
      match_labels = { app = "prometheus" }
    }
    template {
      metadata {
        labels = { app = "prometheus" }
        annotations = {
          # restart Prometheus when its config changes
          config-hash = sha256(kubernetes_config_map.prometheus.data["prometheus.yml"])
        }
      }
      spec {
        service_account_name = kubernetes_service_account.prometheus.metadata[0].name
        container {
          name  = "prometheus"
          image = "prom/prometheus:v3.1.0"
          args  = ["--config.file=/etc/prometheus/prometheus.yml"]
          port {
            container_port = 9090
          }
          volume_mount {
            name       = "config"
            mount_path = "/etc/prometheus"
          }
          resources {
            requests = { cpu = "50m", memory = "128Mi" }
            limits   = { cpu = "500m", memory = "512Mi" }
          }
        }
        volume {
          name = "config"
          config_map {
            name = kubernetes_config_map.prometheus.metadata[0].name
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "prometheus" {
  metadata {
    name      = "prometheus"
    namespace = local.ns
  }
  spec {
    selector = { app = "prometheus" }
    port {
      port        = 9090
      target_port = 9090
    }
  }
}

# ---------- Grafana ----------

resource "kubernetes_config_map" "grafana_provisioning" {
  metadata {
    name      = "grafana-provisioning"
    namespace = local.ns
  }
  data = {
    "datasources.yaml" = <<-EOT
      apiVersion: 1
      datasources:
        - name: Prometheus
          uid: prometheus
          type: prometheus
          access: proxy
          url: http://prometheus:9090
          isDefault: true
    EOT
    "dashboards.yaml"  = <<-EOT
      apiVersion: 1
      providers:
        - name: fraud-detection
          folder: Fraud Detection
          type: file
          options:
            path: /var/lib/grafana/dashboards
    EOT
  }
}

resource "kubernetes_config_map" "grafana_dashboards" {
  metadata {
    name      = "grafana-dashboards"
    namespace = local.ns
  }
  data = {
    "fraud-detection.json" = file("${path.module}/../monitoring/grafana/fraud-detection-dashboard.json")
  }
}

resource "kubernetes_deployment" "grafana" {
  metadata {
    name      = "grafana"
    namespace = local.ns
    labels    = { app = "grafana" }
  }
  spec {
    replicas = 1
    selector {
      match_labels = { app = "grafana" }
    }
    template {
      metadata {
        labels = { app = "grafana" }
        annotations = {
          dashboard-hash = sha256(kubernetes_config_map.grafana_dashboards.data["fraud-detection.json"])
        }
      }
      spec {
        container {
          name  = "grafana"
          image = "grafana/grafana:11.6.0"
          port {
            container_port = 3000
          }
          env {
            name  = "GF_SECURITY_ADMIN_USER"
            value = "admin"
          }
          env {
            name  = "GF_SECURITY_ADMIN_PASSWORD"
            value = "admin"
          }
          # Local demo: open Grafana without a login (admin/admin still works)
          env {
            name  = "GF_AUTH_ANONYMOUS_ENABLED"
            value = "true"
          }
          env {
            name  = "GF_AUTH_ANONYMOUS_ORG_ROLE"
            value = "Admin"
          }
          env {
            name  = "GF_DASHBOARDS_DEFAULT_HOME_DASHBOARD_PATH"
            value = "/var/lib/grafana/dashboards/fraud-detection.json"
          }
          volume_mount {
            name       = "datasources"
            mount_path = "/etc/grafana/provisioning/datasources"
          }
          volume_mount {
            name       = "dashboard-provider"
            mount_path = "/etc/grafana/provisioning/dashboards"
          }
          volume_mount {
            name       = "dashboards"
            mount_path = "/var/lib/grafana/dashboards"
          }
          resources {
            requests = { cpu = "50m", memory = "128Mi" }
            limits   = { cpu = "500m", memory = "512Mi" }
          }
        }
        volume {
          name = "datasources"
          config_map {
            name = kubernetes_config_map.grafana_provisioning.metadata[0].name
            items {
              key  = "datasources.yaml"
              path = "datasources.yaml"
            }
          }
        }
        volume {
          name = "dashboard-provider"
          config_map {
            name = kubernetes_config_map.grafana_provisioning.metadata[0].name
            items {
              key  = "dashboards.yaml"
              path = "dashboards.yaml"
            }
          }
        }
        volume {
          name = "dashboards"
          config_map {
            name = kubernetes_config_map.grafana_dashboards.metadata[0].name
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "grafana" {
  metadata {
    name      = "grafana"
    namespace = local.ns
  }
  spec {
    selector = { app = "grafana" }
    port {
      port        = 3000
      target_port = 3000
    }
  }
}

output "open_monitoring" {
  value = "kubectl -n ${local.ns} port-forward svc/prometheus 9091:9090  |  kubectl -n ${local.ns} port-forward svc/grafana 3001:3000"
}
