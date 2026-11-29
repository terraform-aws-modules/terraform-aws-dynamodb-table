output "dynamodb_table_arn" {
  description = "ARN of the DynamoDB table"
  value       = module.dynamodb_table.dynamodb_table_arn
}

output "dynamodb_table_replica_arns" {
  description = "Map of the Table replicas ARNs"
  value       = module.dynamodb_table.dynamodb_table_replica_arns
}
