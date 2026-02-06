output "primary_endpoint" {
  value = aws_db_instance.primary.endpoint
}

output "replica_endpoint" {
  value = aws_db_instance.replica.endpoint
}

output "primary_db_name" {
  value = aws_db_instance.primary.db_name
}

output "replica_identifier" {
  value = aws_db_instance.replica.identifier
}