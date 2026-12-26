output "s3_bucket_name" {
  description = "Назва S3-бакета для стейтів"
  value       = module.s3_backend.s3_bucket_name
}

output "dynamodb_table_name" {
  description = "Назва таблиці DynamoDB для блокування стейтів"
  value       = module.s3_backend.dynamodb_table_name
}

output "aws_ecr_repository_url" {
  description = "URL ECR репозиторію"
  value       = module.ecr.repository_url
}

output "aws_ecr_repository_name" {
  description = "Назва ECR репозиторію"
  value       = module.ecr.repository_name
}

#-------------EKS-----------------

output "eks_cluster_endpoint" {
  description = "EKS API endpoint for connecting to the cluster"
  value       = module.eks.eks_cluster_endpoint
}

output "eks_cluster_name" {
  description = "Name of the EKS cluster"
  value       = module.eks.eks_cluster_name
}

output "eks_node_role_arn" {
  description = "IAM role ARN for EKS Worker Nodes"
  value       = module.eks.eks_node_role_arn
}


output "jenkins_release_name" {
  value = module.jenkins.jenkins_release_name
}

output "jenkins_namespace" {
  value = module.jenkins.jenkins_namespace
}

output "monitoring_release_name" {
  description = "Helm release name for Prometheus/Grafana stack"
  value       = module.monitoring.release_name
}

output "monitoring_namespace" {
  description = "Namespace where Prometheus/Grafana stack is deployed"
  value       = module.monitoring.namespace
}

output "metrics_server_release_name" {
  description = "Helm release name for metrics-server"
  value       = module.monitoring.metrics_server_release_name
}

output "metrics_server_namespace" {
  description = "Namespace where metrics-server is deployed"
  value       = module.monitoring.metrics_server_namespace
}

output "db_endpoint" {
  description = "Database endpoint (Aurora or standard RDS)"
  value       = module.rds.aurora_cluster_endpoint != null ? module.rds.aurora_cluster_endpoint : module.rds.standard_instance_endpoint
}

output "db_master_secret_arn" {
  description = "Secrets Manager ARN for DB master user password"
  value       = module.rds.master_user_secret_arn
  sensitive   = true
}

output "db_port" {
  description = "Database port (Aurora or standard RDS)"
  value       = module.rds.db_port
}

output "db_name" {
  description = "Database name (Aurora or standard RDS)"
  value       = module.rds.db_name
}

output "eso_role_arn" {
  value       = module.external_secrets.eso_role_arn
  description = "ARN IAM-ролі IRSA для External Secrets Operator"
}

output "django_external_secret_name" {
  value       = module.external_secrets.external_secret_name
  description = "Ім'я Kubernetes Secret / ExternalSecret для чарту Django"
}

output "django_secret_arn" {
  value       = module.external_secrets.django_secret_arn
  sensitive   = true
  description = "ARN секрету DJANGO_SECRET_KEY у AWS Secrets Manager"
}