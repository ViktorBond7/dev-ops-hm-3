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
	value = var.use_aurora ? try(aws_rds_cluster.aurora[0].master_user_secret[0].secret_arn, null) : try(aws_db_instance.standard[0].master_user_secret[0].secret_arn, null)
	sensitive = true
}
