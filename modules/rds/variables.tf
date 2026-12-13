variable "name" {
  description = "Назва інстансу або кластера"
  type        = string
}

variable "engine" {
  type        = string
  default     = "postgres"
}
variable "engine_cluster" {
  type    = string
  default = "aurora-postgresql"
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
  type        = string
  default     = "14.7"
}

variable "instance_class" {
  type        = string
  default     = "db.t3.micro"
}

variable "allocated_storage" {
  type        = number
  default     = 20
}

variable "db_name" {
  type = string
}

variable "username" {
  type = string
}

variable "password" {
  type      = string
  default   = null
  nullable  = true
  sensitive = true
}

variable "manage_master_user_password" {
  description = "If true, AWS manages DB master password in Secrets Manager"
  type        = bool
  default     = true
}

variable "vpc_id" {
  type = string
}

variable "subnet_private_ids" {
  type = list(string)
}

variable "subnet_public_ids" {
  type = list(string)
}

variable "publicly_accessible" {
  type    = bool
  default = false
}

variable "multi_az" {
  type    = bool
  default = false
}

variable "parameters" {
  type    = map(string)
  default = {
    max_connections = "200"
    log_statement   = "ddl"
    work_mem        = "4096"
  }
}

variable "use_aurora" {
  type    = bool
  default = false
}

variable "backup_retention_period" {
  type    = number
  default = 1
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "parameter_group_family_aurora" {
  type    = string
  default = "aurora-postgresql15"
}
variable "engine_version_cluster" {
  type    = string
  default = "15.3"
}
variable "parameter_group_family_rds" {
  type    = string
  default = "postgres15"
}
