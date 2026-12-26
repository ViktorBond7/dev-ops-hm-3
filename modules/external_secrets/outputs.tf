output "eso_role_arn" {
  value       = module.eso_irsa.iam_role_arn
  description = "ARN IAM-ролі IRSA для External Secrets Operator"
}

output "django_secret_arn" {
  value       = data.aws_secretsmanager_secret.django_secret_key.arn
  sensitive   = true
  description = "ARN існуючого секрету DJANGO_SECRET_KEY у AWS Secrets Manager"
}

output "external_secret_name" {
  value       = var.secret_name
  description = "Назва Kubernetes Secret / ExternalSecret, який очікує чарт Django"
}