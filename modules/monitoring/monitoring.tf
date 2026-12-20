resource "helm_release" "kube_prometheus_stack" {
  name       = var.release_name
  namespace  = var.namespace

  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  version    = var.chart_version

  create_namespace = true

  values = [
    file("${path.module}/values.yaml")
  ]
}

resource "helm_release" "metrics_server" {
  name       = var.metrics_server_release_name
  namespace  = var.metrics_server_namespace

  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = var.metrics_server_chart_version

  create_namespace = false

  values = [
    yamlencode({
      args = var.metrics_server_kubelet_insecure_tls ? ["--kubelet-insecure-tls"] : []
    })
  ]
}
