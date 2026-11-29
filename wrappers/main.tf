module "wrapper" {
  source = "../"

  for_each = var.items

  attributes                                = try(each.value.attributes, var.defaults.attributes, {})
  autoscaling                               = try(each.value.autoscaling, var.defaults.autoscaling, {})
  billing_mode                              = try(each.value.billing_mode, var.defaults.billing_mode, "PAY_PER_REQUEST")
  contributor_insights                      = try(each.value.contributor_insights, var.defaults.contributor_insights, null)
  create                                    = try(each.value.create, var.defaults.create, true)
  deletion_protection_enabled               = try(each.value.deletion_protection_enabled, var.defaults.deletion_protection_enabled, true)
  global_secondary_indexes                  = try(each.value.global_secondary_indexes, var.defaults.global_secondary_indexes, {})
  global_table_witness                      = try(each.value.global_table_witness, var.defaults.global_table_witness, null)
  hash_key                                  = try(each.value.hash_key, var.defaults.hash_key, null)
  import_table                              = try(each.value.import_table, var.defaults.import_table, null)
  kinesis_streaming_destinations            = try(each.value.kinesis_streaming_destinations, var.defaults.kinesis_streaming_destinations, {})
  local_secondary_indexes                   = try(each.value.local_secondary_indexes, var.defaults.local_secondary_indexes, {})
  name                                      = try(each.value.name, var.defaults.name, null)
  on_demand_throughput                      = try(each.value.on_demand_throughput, var.defaults.on_demand_throughput, null)
  override_resource_policy_documents        = try(each.value.override_resource_policy_documents, var.defaults.override_resource_policy_documents, [])
  override_stream_resource_policy_documents = try(each.value.override_stream_resource_policy_documents, var.defaults.override_stream_resource_policy_documents, [])
  point_in_time_recovery                    = try(each.value.point_in_time_recovery, var.defaults.point_in_time_recovery, null)
  range_key                                 = try(each.value.range_key, var.defaults.range_key, null)
  read_capacity                             = try(each.value.read_capacity, var.defaults.read_capacity, null)
  region                                    = try(each.value.region, var.defaults.region, null)
  replicas                                  = try(each.value.replicas, var.defaults.replicas, {})
  resource_policy_statements                = try(each.value.resource_policy_statements, var.defaults.resource_policy_statements, null)
  restore_backup_arn                        = try(each.value.restore_backup_arn, var.defaults.restore_backup_arn, null)
  restore_date_time                         = try(each.value.restore_date_time, var.defaults.restore_date_time, null)
  restore_source_name                       = try(each.value.restore_source_name, var.defaults.restore_source_name, null)
  restore_source_table_arn                  = try(each.value.restore_source_table_arn, var.defaults.restore_source_table_arn, null)
  restore_to_latest_time                    = try(each.value.restore_to_latest_time, var.defaults.restore_to_latest_time, null)
  server_side_encryption                    = try(each.value.server_side_encryption, var.defaults.server_side_encryption, null)
  source_resource_policy_documents          = try(each.value.source_resource_policy_documents, var.defaults.source_resource_policy_documents, [])
  source_stream_resource_policy_documents   = try(each.value.source_stream_resource_policy_documents, var.defaults.source_stream_resource_policy_documents, [])
  stream_enabled                            = try(each.value.stream_enabled, var.defaults.stream_enabled, false)
  stream_resource_policy_statements         = try(each.value.stream_resource_policy_statements, var.defaults.stream_resource_policy_statements, null)
  stream_view_type                          = try(each.value.stream_view_type, var.defaults.stream_view_type, null)
  table_class                               = try(each.value.table_class, var.defaults.table_class, null)
  tags                                      = try(each.value.tags, var.defaults.tags, {})
  timeouts = try(each.value.timeouts, var.defaults.timeouts, {
    create = "10m"
    update = "60m"
    delete = "10m"
  })
  ttl             = try(each.value.ttl, var.defaults.ttl, null)
  warm_throughput = try(each.value.warm_throughput, var.defaults.warm_throughput, null)
  write_capacity  = try(each.value.write_capacity, var.defaults.write_capacity, null)
}
