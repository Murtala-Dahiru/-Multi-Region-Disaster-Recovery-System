output "application_url" {
  description = "Failover DNS endpoint"
  value       = "http://${module.route53_failover.failover_dns}"
}

output "primary_alb_dns" {
  value = module.primary_stack.alb_dns_name
}

output "dr_alb_dns" {
  value = module.dr_stack.alb_dns_name
}

output "primary_ecr_url" {
  value = module.primary_stack.ecr_repository_url
}

output "dr_ecr_url" {
  value = module.dr_stack.ecr_repository_url
}

output "rds_primary_endpoint" {
  value     = module.rds.primary_endpoint
  sensitive = true
}

output "rds_replica_endpoint" {
  value     = module.rds.replica_endpoint
  sensitive = true
}