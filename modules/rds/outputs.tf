output "standard_instance_endpoint" {
  description = "Endpoint of standard RDS instance (when use_aurora = false)"
  value       = var.use_aurora ? null : aws_db_instance.standard[0].endpoint
}

output "aurora_cluster_endpoint" {
  description = "Writer endpoint of Aurora cluster (when use_aurora = true)"
  value       = var.use_aurora ? aws_rds_cluster.aurora[0].endpoint : null
}

output "master_user_secret_arn" {
  description = "Secrets Manager ARN for managed master user password"
  value       = var.use_aurora ? try(aws_rds_cluster.aurora[0].master_user_secret[0].secret_arn, null) : try(aws_db_instance.standard[0].master_user_secret[0].secret_arn, null)
  sensitive   = true
}

output "db_port" {
  description = "Database port for current deployment mode"
  value       = var.use_aurora ? try(aws_rds_cluster.aurora[0].port, var.db_port) : try(aws_db_instance.standard[0].port, var.db_port)
}

output "db_name" {
  description = "Database name for current deployment mode"
  value       = var.use_aurora ? try(aws_rds_cluster.aurora[0].database_name, var.db_name) : try(aws_db_instance.standard[0].db_name, var.db_name)
}

output "db_master_secret_arn" {
  value = coalesce(
    try(aws_rds_cluster.aurora[0].master_user_secret[0].secret_arn, null),
    try(aws_db_instance.standard[0].master_user_secret[0].secret_arn, null)
  )
  sensitive   = true
  description = "ARN секрету RDS у AWS Secrets Manager"
}
