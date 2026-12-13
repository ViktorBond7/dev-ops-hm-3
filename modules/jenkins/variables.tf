
variable "cluster_name" {
  description = "Назва Kubernetes кластера"
  type        = string
}

variable "oidc_provider_arn" {
  description = "ARN OIDC провайдера для EKS"
  type        = string
}

variable "oidc_provider_url" {
  description = "URL OIDC провайдера для EKS"
  type        = string
}

# variable "kubeconfig" {
#   description = "Шлях до kubeconfig файлу"
#   type        = string
# }

variable "jenkins_admin_password" {
  type      = string
  sensitive = true
}

variable "github_token" {
  type      = string
  sensitive = true
}

variable "jenkins_admin_user" {
  type = string
}

variable "github_username" {
  type = string
}

variable "ecr_registry" {
  description = "ECR registry hostname, for example 123456789012.dkr.ecr.us-west-2.amazonaws.com"
  type        = string
}