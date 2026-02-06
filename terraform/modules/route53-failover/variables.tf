variable "project_name" {
  type = string
}

variable "domain_name" {
  type        = string
  description = "Root domain name (e.g., example.com)"
}

variable "subdomain" {
  type        = string
  description = "Subdomain for the app (e.g., app.example.com)"
}

variable "primary_alb_dns" {
  type = string
}

variable "primary_alb_zone_id" {
  type = string
}

variable "dr_alb_dns" {
  type = string
}

variable "dr_alb_zone_id" {
  type = string
}

variable "sns_topic_arn" {
  type        = string
  description = "SNS topic for health check alarms"
}