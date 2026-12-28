locals {
  monitoring_images = {
    for name, image in var.monitoring_images : name => {
      registry   = split("/", image)[0]
      repository = join("/", slice(split("/", split(":", image)[0]), 1, length(split("/", split(":", image)[0]))))
      tag        = element(split(":", image), length(split(":", image)) - 1)
      sha        = ""
      pullPolicy = "IfNotPresent"
    }
  }
}

resource "helm_release" "kube_prometheus_stack" {
  name             = "kube-prometheus-stack"
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  version          = "96.11.0"
  namespace        = "monitoring"
  create_namespace = true
  timeout          = 600
  wait             = true
  cleanup_on_fail  = true

  values = [
    yamlencode({
      fullnameOverride = "kube-prometheus-stack"
      crds = {
        upgradeJob = {
          enabled = false
        }
      }
      prometheus = {
        service = {
          type = "LoadBalancer"
          annotations = {
            "service.beta.kubernetes.io/aws-load-balancer-scheme" = "internet-facing"
          }
        }
        prometheusSpec = {
          image   = local.monitoring_images.prometheus
          version = "v${regex("[0-9]+\\.[0-9]+\\.[0-9]+", local.monitoring_images.prometheus.tag)}"
        }
      }
      alertmanager = {
        alertmanagerSpec = {
          image   = local.monitoring_images.alertmanager
          version = "v${regex("[0-9]+\\.[0-9]+\\.[0-9]+", local.monitoring_images.alertmanager.tag)}"
        }
      }
      prometheusOperator = {
        image                                = local.monitoring_images.prometheus_operator
        prometheusDefaultBaseImageRegistry   = local.monitoring_images.prometheus.registry
        prometheusDefaultBaseImage           = local.monitoring_images.prometheus.repository
        alertmanagerDefaultBaseImageRegistry = local.monitoring_images.alertmanager.registry
        alertmanagerDefaultBaseImage         = local.monitoring_images.alertmanager.repository
        prometheusConfigReloader = {
          image = local.monitoring_images.prometheus_config_reloader
        }
        admissionWebhooks = {
          deployment = {
            image = local.monitoring_images.admission_webhook
          }
          patch = {
            image = local.monitoring_images.kube_webhook_certgen
          }
        }
      }
      grafana = {
        service = {
          type = "LoadBalancer"
          annotations = {
            "service.beta.kubernetes.io/aws-load-balancer-scheme" = "internet-facing"
          }
        }
        image = local.monitoring_images.grafana
        sidecar = {
          image = local.monitoring_images.grafana_sidecar
        }
        initChownData = {
          image = local.monitoring_images.grafana_init_chown
        }
        testFramework = {
          enabled = false
        }
      }
      kube-state-metrics = {
        image = local.monitoring_images.kube_state_metrics
      }
      prometheus-node-exporter = {
        version = regex("[0-9]+\\.[0-9]+\\.[0-9]+", local.monitoring_images.node_exporter.tag)
        image = merge(local.monitoring_images.node_exporter, {
          distroless = false
        })
      }
    })
  ]

  depends_on = [
    terraform_data.kubernetes_cleanup,
    aws_eks_cluster.main,
    aws_eks_node_group.main,
    aws_eks_access_policy_association.admin,
    aws_internet_gateway.main,
    aws_route.public_internet,
    aws_vpc_endpoint.interface,
    aws_vpc_endpoint.s3,
  ]
}

data "kubernetes_service" "prometheus" {
  metadata {
    name      = "kube-prometheus-stack-prometheus"
    namespace = helm_release.kube_prometheus_stack.namespace
  }
}

data "kubernetes_service" "grafana" {
  metadata {
    name      = "kube-prometheus-stack-grafana"
    namespace = helm_release.kube_prometheus_stack.namespace
  }
}
