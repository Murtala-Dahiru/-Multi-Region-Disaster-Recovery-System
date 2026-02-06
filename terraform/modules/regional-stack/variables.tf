variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "region" {
  type        = string
  description = "AWS region for this stack"
}

variable "vpc_cidr" {
  type = string
}

variable "is_primary" {
  type        = bool
  description = "Whether this is the primary region"
  default     = false
}

variable "desired_count" {
  type        = number
  description = "Desired ECS task count for primary region"
  default     = 2
}

variable "task_cpu" {
  type    = string
  default = "256"
}

variable "task_memory" {
  type    = string
  default = "512"
}

variable "db_endpoint" {
  type        = string
  description = "RDS endpoint for this region"
}