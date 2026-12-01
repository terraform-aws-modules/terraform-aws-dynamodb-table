output "dynamodb_table_name" {
  description = "Name of the table"
  value       = try(local.table.name, null)
}

output "dynamodb_table_arn" {
  description = "ARN of the table"
  value       = try(local.table.arn, null)
}

output "dynamodb_table_id" {
  description = "ID of the table, which is its name"
  value       = try(local.table.id, null)
}

output "dynamodb_table_stream_arn" {
  description = "ARN of the table stream, when `stream_enabled` is `true`"
  value       = try(local.table.stream_arn, null)
}

output "dynamodb_table_stream_label" {
  description = "Timestamp, in ISO 8601 format, of the table stream"
  value       = try(local.table.stream_label, null)
}

output "dynamodb_table_replicas" {
  description = "Replicas by Region, with all their attributes"
  value       = local.replicas
}

output "dynamodb_table_replica_arns" {
  description = "ARNs of the replicas by Region"
  value       = { for k, v in local.replicas : k => v.arn }
}

output "dynamodb_table_replica_stream_arns" {
  description = "ARNs of the replica streams by Region"
  value       = { for k, v in local.replicas : k => v.stream_arn }
}

output "dynamodb_table_replica_stream_labels" {
  description = "Timestamps, in ISO 8601 format, of the replica streams by Region"
  value       = { for k, v in local.replicas : k => v.stream_label }
}

output "dynamodb_table_global_secondary_indexes" {
  description = "Global secondary indexes by key, each with its `arn` and `name`"
  value       = { for k, v in local.gsi : k => { arn = v.arn, name = v.index_name } }
}

output "dynamodb_table_resource_policy_revision_id" {
  description = "Revision ID of the table resource policy"
  value       = try(aws_dynamodb_resource_policy.this[0].revision_id, null)
}
