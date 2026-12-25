locals {
  otel_name      = "otel-collector"
  otel_namespace = "observability"
  otel_labels    = { app = local.otel_name }
  oidc_issuer    = replace(aws_eks_cluster.main.identity[0].oidc[0].issuer, "https://", "")

  otel_config = templatefile("${path.module}/otel-collector-config.yaml.tftpl", {
    aws_region            = var.aws_region
    cluster_name          = aws_eks_cluster.main.name
    namespace             = local.otel_namespace
    remote_write_endpoint = "${aws_prometheus_workspace.main.prometheus_endpoint}api/v1/remote_write"
  })
}

resource "kubernetes_namespace_v1" "observability" {
  metadata {
    name = local.otel_namespace
  }

  # Keeps cluster access and nodes in place until these objects are destroyed.
  depends_on = [
    aws_eks_access_policy_association.admin,
    aws_eks_node_group.main,
  ]
}

resource "kubernetes_service_account_v1" "otel_collector" {
  metadata {
    name      = local.otel_name
    namespace = kubernetes_namespace_v1.observability.metadata[0].name
    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.otel_collector.arn
    }
  }
}

resource "kubernetes_cluster_role_v1" "otel_collector" {
  metadata {
    name = local.otel_name
  }

  rule {
    api_groups = [""]
    resources = [
      "events", "namespaces", "namespaces/status", "nodes", "nodes/spec", "pods", "pods/status",
      "replicationcontrollers", "replicationcontrollers/status", "resourcequotas", "services",
    ]
    verbs = ["get", "list", "watch"]
  }

  rule {
    api_groups = [""]
    resources  = ["nodes/stats"]
    verbs      = ["get"]
  }

  rule {
    api_groups = ["apps"]
    resources  = ["daemonsets", "deployments", "replicasets", "statefulsets"]
    verbs      = ["get", "list", "watch"]
  }

  rule {
    api_groups = ["batch"]
    resources  = ["jobs", "cronjobs"]
    verbs      = ["get", "list", "watch"]
  }

  rule {
    api_groups = ["autoscaling"]
    resources  = ["horizontalpodautoscalers"]
    verbs      = ["get", "list", "watch"]
  }

  depends_on = [aws_eks_access_policy_association.admin]
}

resource "kubernetes_cluster_role_binding_v1" "otel_collector" {
  metadata {
    name = local.otel_name
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role_v1.otel_collector.metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account_v1.otel_collector.metadata[0].name
    namespace = local.otel_namespace
  }
}

resource "kubernetes_role_v1" "otel_collector_leases" {
  metadata {
    name      = "${local.otel_name}-leases"
    namespace = kubernetes_namespace_v1.observability.metadata[0].name
  }

  rule {
    api_groups = ["coordination.k8s.io"]
    resources  = ["leases"]
    verbs      = ["get", "list", "watch", "create", "update", "patch"]
  }
}

resource "kubernetes_role_binding_v1" "otel_collector_leases" {
  metadata {
    name      = "${local.otel_name}-leases"
    namespace = kubernetes_namespace_v1.observability.metadata[0].name
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role_v1.otel_collector_leases.metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account_v1.otel_collector.metadata[0].name
    namespace = local.otel_namespace
  }
}

resource "kubernetes_config_map_v1" "otel_collector" {
  metadata {
    name      = local.otel_name
    namespace = kubernetes_namespace_v1.observability.metadata[0].name
  }

  data = {
    "config.yaml" = local.otel_config
  }
}

resource "kubernetes_daemon_set_v1" "otel_collector" {
  metadata {
    name      = local.otel_name
    namespace = kubernetes_namespace_v1.observability.metadata[0].name
    labels    = local.otel_labels
  }

  spec {
    selector {
      match_labels = local.otel_labels
    }

    template {
      metadata {
        labels = local.otel_labels
        annotations = {
          # Restarts the collector when its config changes.
          "checksum/config" = sha256(local.otel_config)
        }
      }

      spec {
        service_account_name = kubernetes_service_account_v1.otel_collector.metadata[0].name

        node_selector = {
          "kubernetes.io/os" = "linux"
        }

        container {
          name  = "collector"
          image = var.otel_collector_image
          args  = ["--config=/etc/otel/config.yaml"]

          env {
            name = "NODE_NAME"
            value_from {
              field_ref {
                field_path = "spec.nodeName"
              }
            }
          }

          env {
            name = "NODE_IP"
            value_from {
              field_ref {
                field_path = "status.hostIP"
              }
            }
          }

          resources {
            requests = { cpu = "100m", memory = "200Mi" }
            limits   = { memory = "400Mi" }
          }

          security_context {
            allow_privilege_escalation = false
            read_only_root_filesystem  = true
            capabilities {
              drop = ["ALL"]
            }
          }

          readiness_probe {
            http_get {
              path = "/"
              port = 13133
            }
          }

          liveness_probe {
            initial_delay_seconds = 15
            http_get {
              path = "/"
              port = 13133
            }
          }

          volume_mount {
            name       = "config"
            mount_path = "/etc/otel"
          }

          volume_mount {
            name              = "hostfs"
            mount_path        = "/hostfs"
            read_only         = true
            mount_propagation = "HostToContainer"
          }
        }

        volume {
          name = "config"
          config_map {
            name = kubernetes_config_map_v1.otel_collector.metadata[0].name
          }
        }

        volume {
          name = "hostfs"
          host_path {
            path = "/"
          }
        }
      }
    }
  }

  depends_on = [
    aws_iam_role_policy.otel_collector,
    kubernetes_cluster_role_binding_v1.otel_collector,
    kubernetes_role_binding_v1.otel_collector_leases,
  ]
}
