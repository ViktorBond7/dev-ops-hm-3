variable "jenkins_admin_user" {
  type = string
}

variable "jenkins_admin_password" {
  type      = string
  sensitive = true
}

variable "github_username" {
  type = string
}

variable "github_token" {
  type      = string
  sensitive = true
}

variable "db_password" {
  type      = string
  default   = null
  nullable  = true
  sensitive = true
}

variable "aws_region" {
  type    = string
  default = "us-west-2"
}