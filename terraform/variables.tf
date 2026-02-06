variable "project_name" {
  type    = string
  default = "dr-app"
}

variable "environment" {
  type    = string
  default = "prod"
}

variable "primary_region" {
  type    = string
  default = "us-east-1"
}

variable "dr_region" {
  type    = string
  default = "us-west-2"
}

variable "primary_vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "dr_vpc_cidr" {
  type    = string
  default = "10.1.0.0/16"
}

variable "primary_desired_count" {
  type    = number
  default = 2
}

variable "task_cpu" {
  type    = string
  default = "256"
}

variable "task_memory" {
  type    = string
  default = "512"
}

variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "database_name" {
  type    = string
  default = "appdb"
}

variable "database_username" {
  type    = string
  default = "dbadmin"
}

variable "domain_name" {
  type        = string
  description = "Root domain (must be registered in Route 53)"
}

variable "subdomain" {
  type        = string
  description = "Subdomain for the application"
  default     = "app"
}

variable "alert_email" {
  type        = string
  description = "Email address for failover alerts"
}