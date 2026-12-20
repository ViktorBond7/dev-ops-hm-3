variable "release_name" {
  description = "Helm release name for monitoring stack"
  type        = string
  default     = "monitoring"
}

variable "namespace" {
  description = "Kubernetes namespace for Prometheus/Grafana"
  type        = string
  default     = "monitoring"
}

variable "chart_version" {
  description = "Version of kube-prometheus-stack chart"
  type        = string
  default     = "67.8.0"
}

variable "metrics_server_release_name" {
  description = "Helm release name for metrics-server"
  type        = string
  default     = "metrics-server"
}

variable "metrics_server_namespace" {
  description = "Kubernetes namespace for metrics-server"
  type        = string
  default     = "kube-system"
}

variable "metrics_server_chart_version" {
  description = "Version of metrics-server Helm chart"
  type        = string
  default     = "3.12.2"
}

variable "metrics_server_kubelet_insecure_tls" {
  description = "Enable --kubelet-insecure-tls for metrics-server (often required in managed clusters)"
  type        = bool
  default     = true
}
