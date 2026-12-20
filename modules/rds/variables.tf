variable "name" {
  description = "Назва інстансу або кластера"
  type        = string
}

variable "engine" {
  description = "Database engine for standard RDS instance"
  type        = string
  default     = "postgres"
}
variable "engine_cluster" {
  description = "Database engine for Aurora cluster"
  type        = string
  default     = "aurora-postgresql"
}

variable "aurora_instance_count" {
  description = "Total Aurora instances in cluster (includes writer). Minimum 1."
  type        = number
  default     = 2 # 1 writer + 1 reader

  validation {
    condition     = var.aurora_instance_count >= 1
    error_message = "aurora_instance_count must be >= 1."
  }
}
variable "engine_version" {
  description = "Database engine version for standard RDS instance"
  type        = string
  default     = "17.7"
}

variable "instance_class" {
  description = "Instance class for DB compute resources"
  type        = string
  default     = "db.t3.micro"
}

variable "allocated_storage" {
  description = "Allocated storage in GiB for standard RDS instance"
  type        = number
  default     = 20
}

variable "db_name" {
  description = "Initial database name to create"
  type        = string
}

variable "username" {
  description = "Master username for database access"
  type        = string
}

variable "password" {
  description = "Master password when manage_master_user_password is false"
  type        = string
  default     = null
  nullable    = true
  sensitive   = true
}

variable "manage_master_user_password" {
  description = "If true, AWS manages DB master password in Secrets Manager"
  type        = bool
  default     = true
}

variable "vpc_id" {
  description = "VPC ID where database security group is created"
  type        = string
}

variable "vpc_cidr_block" {
  description = "VPC CIDR block allowed to access database port"
  type        = string
}

variable "subnet_private_ids" {
  description = "Private subnet IDs used when publicly_accessible is false"
  type        = list(string)
}

variable "subnet_public_ids" {
  description = "Public subnet IDs used when publicly_accessible is true"
  type        = list(string)
}

variable "publicly_accessible" {
  description = "Whether DB instances should have public accessibility"
  type        = bool
  default     = false
}

variable "multi_az" {
  description = "Enable Multi-AZ deployment for standard RDS instance"
  type        = bool
  default     = false
}

variable "db_port" {
  description = "Database port exposed by the security group"
  type        = number
  default     = 5432
}

variable "parameters" {
  description = "Database parameter map applied to RDS/Aurora parameter groups"
  type        = map(string)
  default = {
    max_connections = "200"
    log_statement   = "ddl"
    work_mem        = "4096"
  }
}

variable "use_aurora" {
  description = "If true create Aurora resources, otherwise create standard RDS instance"
  type        = bool
  default     = false
}

variable "backup_retention_period" {
  description = "Backup retention period in days"
  type        = number
  default     = 1
}

variable "tags" {
  description = "Common tags applied to module resources"
  type        = map(string)
  default     = {}
}

variable "parameter_group_family_aurora" {
  description = "Parameter group family for Aurora cluster"
  type        = string
  default     = "aurora-postgresql15"
}
variable "engine_version_cluster" {
  description = "Database engine version for Aurora cluster"
  type        = string
  default     = "15.3"
}
variable "parameter_group_family_rds" {
  description = "Parameter group family for standard RDS instance"
  type        = string
  default     = "postgres17"
}
