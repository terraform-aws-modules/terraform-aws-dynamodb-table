variable "restore_date_time" {
  description = "Point in time, in RFC 3339 format, to restore the source table to. Defaults to the latest restorable time"
  type        = string
  default     = null
}

variable "backup_arn" {
  description = "ARN of an on-demand DynamoDB backup to restore into a new table. No table is restored when null"
  type        = string
  default     = null
}
