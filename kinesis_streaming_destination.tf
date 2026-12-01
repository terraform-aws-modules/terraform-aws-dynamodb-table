resource "aws_dynamodb_kinesis_streaming_destination" "this" {
  for_each = var.create ? var.kinesis_streaming_destinations : {}

  region                                   = var.region
  table_name                               = local.table.name
  stream_arn                               = each.value.stream_arn
  approximate_creation_date_time_precision = each.value.approximate_creation_date_time_precision
}
