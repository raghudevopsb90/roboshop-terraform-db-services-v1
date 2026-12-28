monitoring_images = {
  prometheus                 = "633788536644.dkr.ecr.us-east-1.amazonaws.com/prometheus:v3.17.0-distroless"
  prometheus_operator        = "633788536644.dkr.ecr.us-east-1.amazonaws.com/prometheus-operator:v0.96.0"
  prometheus_config_reloader = "633788536644.dkr.ecr.us-east-1.amazonaws.com/prometheus-config-reloader:v0.96.0"
  alertmanager               = "633788536644.dkr.ecr.us-east-1.amazonaws.com/alertmanager:v0.35.1-distroless"
  grafana                    = "633788536644.dkr.ecr.us-east-1.amazonaws.com/grafana:13.4.1-distroless"
  grafana_sidecar            = "633788536644.dkr.ecr.us-east-1.amazonaws.com/k8s-sidecar:2.20.0"
  grafana_init_chown         = "633788536644.dkr.ecr.us-east-1.amazonaws.com/busybox:1.38.0"
  kube_state_metrics         = "633788536644.dkr.ecr.us-east-1.amazonaws.com/kube-state-metrics:v2.21.0"
  node_exporter              = "633788536644.dkr.ecr.us-east-1.amazonaws.com/node-exporter:v1.13.1-distroless"
  admission_webhook          = "633788536644.dkr.ecr.us-east-1.amazonaws.com/admission-webhook:v0.96.0"
  kube_webhook_certgen       = "633788536644.dkr.ecr.us-east-1.amazonaws.com/kube-webhook-certgen:1.11.4"
}
