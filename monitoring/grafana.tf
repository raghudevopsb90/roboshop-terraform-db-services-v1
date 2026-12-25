# Read-only Grafana for the EKS metrics. No public address: reach it with kubectl port-forward.
# Dashboards live in grafana/dashboards. Anything saved only in the UI is lost when the pod restarts.
locals {
  grafana_name   = "grafana"
  grafana_labels = { app = local.grafana_name }

  grafana_datasources = yamlencode({
    apiVersion = 1
    datasources = [{
      name      = "EKS metrics"
      uid       = "amp"
      type      = "grafana-amazonprometheus-datasource"
      access    = "proxy"
      url       = trimsuffix(aws_prometheus_workspace.main.prometheus_endpoint, "/")
      isDefault = true
      editable  = false
      jsonData = {
        httpMethod    = "POST"
        timeInterval  = "60s"
        sigV4Auth     = true
        sigV4AuthType = "default"
        sigV4Region   = var.aws_region
      }
    }]
  })

  grafana_dashboard_provider = yamlencode({
    apiVersion = 1
    providers = [{
      name    = "terraform"
      type    = "file"
      options = { path = "/etc/grafana/dashboards" }
    }]
  })

  grafana_dashboards = {
    for f in fileset("${path.module}/grafana/dashboards", "*.json") : f => file("${path.module}/grafana/dashboards/${f}")
  }
}

resource "aws_iam_role" "grafana" {
  name = "${var.vpc_name}-eks-grafana"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.eks.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.oidc_issuer}:aud" = "sts.amazonaws.com"
          "${local.oidc_issuer}:sub" = "system:serviceaccount:${local.otel_namespace}:${local.grafana_name}"
        }
      }
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "grafana" {
  name = "amp-query"
  role = aws_iam_role.grafana.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["aps:GetLabels", "aps:GetMetricMetadata", "aps:GetSeries", "aps:QueryMetrics"]
      Resource = aws_prometheus_workspace.main.arn
    }]
  })
}

resource "random_password" "grafana_admin" {
  length  = 24
  special = false
}

resource "kubernetes_secret_v1" "grafana" {
  metadata {
    name      = local.grafana_name
    namespace = kubernetes_namespace_v1.observability.metadata[0].name
  }

  data = {
    admin-password = random_password.grafana_admin.result
  }
}

resource "kubernetes_service_account_v1" "grafana" {
  metadata {
    name      = local.grafana_name
    namespace = kubernetes_namespace_v1.observability.metadata[0].name
    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.grafana.arn
    }
  }

  # Grafana never calls the Kubernetes API. The AWS token is mounted separately.
  automount_service_account_token = false
}

resource "kubernetes_config_map_v1" "grafana_provisioning" {
  metadata {
    name      = "${local.grafana_name}-provisioning"
    namespace = kubernetes_namespace_v1.observability.metadata[0].name
  }

  data = {
    "datasources.yaml" = local.grafana_datasources
    "dashboards.yaml"  = local.grafana_dashboard_provider
  }
}

resource "kubernetes_config_map_v1" "grafana_dashboards" {
  metadata {
    name      = "${local.grafana_name}-dashboards"
    namespace = kubernetes_namespace_v1.observability.metadata[0].name
  }

  data = local.grafana_dashboards
}

resource "kubernetes_deployment_v1" "grafana" {
  metadata {
    name      = local.grafana_name
    namespace = kubernetes_namespace_v1.observability.metadata[0].name
    labels    = local.grafana_labels
  }

  spec {
    replicas = 1

    selector {
      match_labels = local.grafana_labels
    }

    template {
      metadata {
        labels = local.grafana_labels
        annotations = {
          # Restarts Grafana when its config or dashboards change.
          "checksum/config" = sha256(jsonencode([
            local.grafana_datasources, local.grafana_dashboard_provider, local.grafana_dashboards,
          ]))
        }
      }

      spec {
        service_account_name            = kubernetes_service_account_v1.grafana.metadata[0].name
        automount_service_account_token = false

        security_context {
          run_as_non_root = true
          run_as_user     = 472
          fs_group        = 472
        }

        container {
          name  = "grafana"
          image = var.grafana_image

          port {
            name           = "http"
            container_port = 3000
          }

          env {
            name = "GF_SECURITY_ADMIN_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret_v1.grafana.metadata[0].name
                key  = "admin-password"
              }
            }
          }

          dynamic "env" {
            for_each = {
              GF_AUTH_SIGV4_AUTH_ENABLED                = "true"
              GF_DASHBOARDS_DEFAULT_HOME_DASHBOARD_PATH = "/etc/grafana/dashboards/eks.json"
              # Lets the data source plugin see the pod's IAM role settings.
              GF_PLUGINS_FORWARD_HOST_ENV_VARS = "grafana-amazonprometheus-datasource"
              # The pod has no internet route.
              GF_ANALYTICS_CHECK_FOR_PLUGIN_UPDATES = "false"
              GF_ANALYTICS_CHECK_FOR_UPDATES        = "false"
              GF_ANALYTICS_REPORTING_ENABLED        = "false"
              GF_PLUGINS_PREINSTALL_DISABLED        = "true"
            }
            content {
              name  = env.key
              value = env.value
            }
          }

          resources {
            requests = { cpu = "100m", memory = "256Mi" }
            limits   = { memory = "768Mi" }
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
              path = "/api/health"
              port = 3000
            }
          }

          liveness_probe {
            initial_delay_seconds = 60
            http_get {
              path = "/api/health"
              port = 3000
            }
          }

          volume_mount {
            name       = "data"
            mount_path = "/var/lib/grafana"
          }

          volume_mount {
            name       = "tmp"
            mount_path = "/tmp"
          }

          volume_mount {
            name       = "provisioning"
            mount_path = "/etc/grafana/provisioning/datasources/datasources.yaml"
            sub_path   = "datasources.yaml"
          }

          volume_mount {
            name       = "provisioning"
            mount_path = "/etc/grafana/provisioning/dashboards/dashboards.yaml"
            sub_path   = "dashboards.yaml"
          }

          volume_mount {
            name       = "dashboards"
            mount_path = "/etc/grafana/dashboards"
          }
        }

        volume {
          name = "data"
          empty_dir {}
        }

        volume {
          name = "tmp"
          empty_dir {}
        }

        volume {
          name = "provisioning"
          config_map {
            name = kubernetes_config_map_v1.grafana_provisioning.metadata[0].name
          }
        }

        volume {
          name = "dashboards"
          config_map {
            name = kubernetes_config_map_v1.grafana_dashboards.metadata[0].name
          }
        }
      }
    }
  }

  depends_on = [aws_iam_role_policy.grafana]
}

resource "kubernetes_service_v1" "grafana" {
  metadata {
    name      = local.grafana_name
    namespace = kubernetes_namespace_v1.observability.metadata[0].name
  }

  spec {
    selector = local.grafana_labels

    port {
      port        = 80
      target_port = 3000
    }
  }
}
