variable "cluster_name" {
  type        = string
  description = "Назва EKS-кластера (використовується у префіксах IAM-ресурсів)"
}

variable "aws_region" {
  type        = string
  default     = "us-west-2"
  description = "AWS-регіон для Secrets Manager та ESO"
}

variable "oidc_provider_arn" {
  type        = string
  description = "ARN OIDC-провайдера EKS-кластера для IRSA"
}

variable "db_master_secret_arn" {
  type        = string
  sensitive   = true
  description = "ARN секрету RDS у AWS Secrets Manager (з terraform output -raw db_master_secret_arn)"
}

variable "django_secret_name" {
  type        = string
  default     = "myapp/django-secret-key"
  description = "Назва існуючого секрету Django у Secrets Manager (створеного в терміналі)"
}

variable "secret_name" {
  type        = string
  default     = "django-app-secret"
  description = "Назва Kubernetes Secret, який створює ExternalSecret"
}

variable "target_namespace" {
  type        = string
  default     = "default"
  description = "Namespace для ExternalSecret та цільового Secret"
}