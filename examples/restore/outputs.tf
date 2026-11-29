output "source_table_arn" {
  description = "ARN of the source table"
  value       = module.source_table.dynamodb_table_arn
}

output "restored_by_name_arn" {
  description = "ARN of the table restored by source table name"
  value       = module.restored_by_name.dynamodb_table_arn
}

output "restored_by_arn_arn" {
  description = "ARN of the table restored by source table ARN"
  value       = module.restored_by_arn.dynamodb_table_arn
}

output "restored_from_backup_arn" {
  description = "ARN of the table restored from a backup. Null when no backup is given"
  value       = module.restored_from_backup.dynamodb_table_arn
}
