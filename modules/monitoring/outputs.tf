output "release_name" {
  description = "Monitoring Helm release name"
  value       = helm_release.kube_prometheus_stack.name
}

output "namespace" {
  description = "Monitoring namespace"
  value       = helm_release.kube_prometheus_stack.namespace
}

output "metrics_server_release_name" {
  description = "metrics-server Helm release name"
  value       = helm_release.metrics_server.name
}

output "metrics_server_namespace" {
  description = "metrics-server namespace"
  value       = helm_release.metrics_server.namespace
}
