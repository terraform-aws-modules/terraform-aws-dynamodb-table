locals {
  provisioned = var.billing_mode == "PROVISIONED"

  # `this` and `autoscaled` differ only in lifecycle: ignore_changes cannot be conditional
  table = one(concat(aws_dynamodb_table.this, aws_dynamodb_table.autoscaled))

  local_secondary_indexes = { for k, v in var.local_secondary_indexes : k => merge(v, { name = coalesce(v.name, k) }) }

  # The table only declares attributes for its own keys; global secondary index keys belong to the index
  table_key_names  = compact(concat([var.hash_key, var.range_key], values(local.local_secondary_indexes)[*].range_key))
  table_attributes = { for name, type in var.attributes : name => type if contains(local.table_key_names, name) }

  restore_gsi_valid = length(var.global_secondary_indexes) == 0 || alltrue([for v in [var.restore_backup_arn, var.restore_source_name, var.restore_source_table_arn] : v == null])

  replica_modes_strong = length([for r in values(var.replicas) : r if r.consistency_mode == "STRONG"])
  mrsc_valid = (
    var.global_table_witness == null && local.replica_modes_strong == 0 ||
    var.global_table_witness != null && length(var.replicas) == 1 && local.replica_modes_strong == 1 ||
    var.global_table_witness == null && length(var.replicas) == 2 && local.replica_modes_strong == 2
  )

  # Replicas of a PROVISIONED table are only accepted when the write capacity of the table and of every index is autoscaled
  index_writes_autoscaled = alltrue([for v in local.global_secondary_indexes : v.autoscaled && try(v.autoscaling.write, null) != null])
  replica_capacity_valid  = length(var.replicas) == 0 || !local.provisioned || (local.autoscaling_write != null && local.index_writes_autoscaled)

  # An index's own autoscaling needs the table's
  gsi_autoscaling_valid = var.autoscaling.enabled || alltrue([for v in var.global_secondary_indexes : !try(v.autoscaling.enabled, false)])

  # Eventually consistent replicas need a stream with both item images; DynamoDB turns one on otherwise
  replica_stream_valid = length(var.replicas) == 0 || local.replica_modes_strong > 0 || (var.stream_enabled && var.stream_view_type == "NEW_AND_OLD_IMAGES")

  stream_policy_valid = var.stream_enabled || (var.stream_resource_policy_statements == null && length(var.source_stream_resource_policy_documents) == 0 && length(var.override_stream_resource_policy_documents) == 0)
}

moved {
  from = aws_dynamodb_table.autoscaled_gsi_ignore
  to   = aws_dynamodb_table.autoscaled
}

resource "aws_dynamodb_table" "this" {
  count = var.create && !var.autoscaling.enabled ? 1 : 0

  name                        = var.name
  billing_mode                = var.billing_mode
  hash_key                    = var.hash_key
  range_key                   = var.range_key
  read_capacity               = local.provisioned ? var.read_capacity : null
  write_capacity              = local.provisioned ? var.write_capacity : null
  stream_enabled              = var.stream_enabled
  stream_view_type            = var.stream_view_type
  table_class                 = var.table_class
  deletion_protection_enabled = var.deletion_protection_enabled
  region                      = var.region
  restore_backup_arn          = var.restore_backup_arn
  restore_date_time           = var.restore_date_time
  restore_source_name         = var.restore_source_name
  restore_source_table_arn    = var.restore_source_table_arn
  restore_to_latest_time      = var.restore_to_latest_time

  dynamic "ttl" {
    for_each = var.ttl != null ? [var.ttl] : []

    content {
      enabled        = ttl.value.enabled
      attribute_name = ttl.value.attribute_name
    }
  }

  dynamic "point_in_time_recovery" {
    for_each = var.point_in_time_recovery != null ? [var.point_in_time_recovery] : []

    content {
      enabled                 = point_in_time_recovery.value.enabled
      recovery_period_in_days = point_in_time_recovery.value.recovery_period_in_days
    }
  }

  dynamic "server_side_encryption" {
    for_each = var.server_side_encryption != null ? [var.server_side_encryption] : []

    content {
      enabled     = server_side_encryption.value.enabled
      kms_key_arn = server_side_encryption.value.kms_key_arn
    }
  }

  dynamic "attribute" {
    for_each = local.table_attributes

    content {
      name = attribute.key
      type = attribute.value
    }
  }

  dynamic "local_secondary_index" {
    for_each = local.local_secondary_indexes

    content {
      name               = local_secondary_index.value.name
      range_key          = local_secondary_index.value.range_key
      projection_type    = local_secondary_index.value.projection_type
      non_key_attributes = local_secondary_index.value.non_key_attributes
    }
  }

  dynamic "replica" {
    for_each = var.replicas

    content {
      region_name                 = replica.key
      kms_key_arn                 = replica.value.kms_key_arn
      propagate_tags              = replica.value.propagate_tags
      point_in_time_recovery      = replica.value.point_in_time_recovery
      deletion_protection_enabled = replica.value.deletion_protection_enabled
      consistency_mode            = replica.value.consistency_mode
    }
  }

  dynamic "global_table_witness" {
    for_each = var.global_table_witness != null ? [var.global_table_witness] : []

    content {
      region_name = global_table_witness.value.region_name
    }
  }

  dynamic "import_table" {
    for_each = var.import_table != null ? [var.import_table] : []

    content {
      input_format           = import_table.value.input_format
      input_compression_type = import_table.value.input_compression_type

      dynamic "input_format_options" {
        for_each = import_table.value.input_format_options != null ? [import_table.value.input_format_options] : []

        content {
          dynamic "csv" {
            for_each = input_format_options.value.csv != null ? [input_format_options.value.csv] : []

            content {
              delimiter   = csv.value.delimiter
              header_list = csv.value.header_list
            }
          }
        }
      }

      s3_bucket_source {
        bucket       = import_table.value.s3_bucket_source.bucket
        bucket_owner = import_table.value.s3_bucket_source.bucket_owner
        key_prefix   = import_table.value.s3_bucket_source.key_prefix
      }
    }
  }

  dynamic "on_demand_throughput" {
    for_each = var.on_demand_throughput != null ? [var.on_demand_throughput] : []

    content {
      max_read_request_units  = on_demand_throughput.value.max_read_request_units
      max_write_request_units = on_demand_throughput.value.max_write_request_units
    }
  }

  dynamic "warm_throughput" {
    for_each = var.warm_throughput != null ? [var.warm_throughput] : []

    content {
      read_units_per_second  = warm_throughput.value.read_units_per_second
      write_units_per_second = warm_throughput.value.write_units_per_second
    }
  }

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []

    content {
      create = timeouts.value.create
      update = timeouts.value.update
      delete = timeouts.value.delete
    }
  }

  tags = merge(
    var.tags,
    {
      "Name" = format("%s", var.name)
    },
  )

  lifecycle {
    precondition {
      condition     = !local.provisioned || (var.read_capacity != null && var.write_capacity != null)
      error_message = "read_capacity and write_capacity are required when billing_mode is PROVISIONED."
    }

    precondition {
      condition     = local.restore_gsi_valid
      error_message = "global_secondary_indexes must be empty when a restore_* input is set: a restored table brings back the source table's indexes. Adopt them after the restore."
    }

    precondition {
      condition     = local.mrsc_valid
      error_message = "Multi-Region Strong Consistency requires either two replicas, or one replica and global_table_witness, all with consistency_mode STRONG. global_table_witness requires exactly one STRONG replica."
    }

    precondition {
      condition     = local.replica_capacity_valid
      error_message = "Replicas on a PROVISIONED table require autoscaling.enabled with autoscaling.write set, and an autoscaling object with write set on every global secondary index: DynamoDB rejects fixed-capacity tables and indexes in a global table."
    }

    precondition {
      condition     = local.gsi_autoscaling_valid
      error_message = "A global_secondary_indexes autoscaling block requires autoscaling.enabled = true, or remove the block."
    }

    precondition {
      condition     = local.stream_policy_valid
      error_message = "The stream resource policy inputs require stream_enabled = true."
    }

    precondition {
      condition     = local.replica_stream_valid
      error_message = "Replicas with eventual consistency require stream_enabled = true and stream_view_type = \"NEW_AND_OLD_IMAGES\"."
    }
  }
}

resource "aws_dynamodb_table" "autoscaled" {
  count = var.create && var.autoscaling.enabled ? 1 : 0

  name                        = var.name
  billing_mode                = var.billing_mode
  hash_key                    = var.hash_key
  range_key                   = var.range_key
  read_capacity               = local.provisioned ? var.read_capacity : null
  write_capacity              = local.provisioned ? var.write_capacity : null
  stream_enabled              = var.stream_enabled
  stream_view_type            = var.stream_view_type
  table_class                 = var.table_class
  deletion_protection_enabled = var.deletion_protection_enabled
  region                      = var.region
  restore_backup_arn          = var.restore_backup_arn
  restore_date_time           = var.restore_date_time
  restore_source_name         = var.restore_source_name
  restore_source_table_arn    = var.restore_source_table_arn
  restore_to_latest_time      = var.restore_to_latest_time

  dynamic "ttl" {
    for_each = var.ttl != null ? [var.ttl] : []

    content {
      enabled        = ttl.value.enabled
      attribute_name = ttl.value.attribute_name
    }
  }

  dynamic "point_in_time_recovery" {
    for_each = var.point_in_time_recovery != null ? [var.point_in_time_recovery] : []

    content {
      enabled                 = point_in_time_recovery.value.enabled
      recovery_period_in_days = point_in_time_recovery.value.recovery_period_in_days
    }
  }

  dynamic "server_side_encryption" {
    for_each = var.server_side_encryption != null ? [var.server_side_encryption] : []

    content {
      enabled     = server_side_encryption.value.enabled
      kms_key_arn = server_side_encryption.value.kms_key_arn
    }
  }

  dynamic "attribute" {
    for_each = local.table_attributes

    content {
      name = attribute.key
      type = attribute.value
    }
  }

  dynamic "local_secondary_index" {
    for_each = local.local_secondary_indexes

    content {
      name               = local_secondary_index.value.name
      range_key          = local_secondary_index.value.range_key
      projection_type    = local_secondary_index.value.projection_type
      non_key_attributes = local_secondary_index.value.non_key_attributes
    }
  }

  dynamic "replica" {
    for_each = var.replicas

    content {
      region_name                 = replica.key
      kms_key_arn                 = replica.value.kms_key_arn
      propagate_tags              = replica.value.propagate_tags
      point_in_time_recovery      = replica.value.point_in_time_recovery
      deletion_protection_enabled = replica.value.deletion_protection_enabled
      consistency_mode            = replica.value.consistency_mode
    }
  }

  dynamic "global_table_witness" {
    for_each = var.global_table_witness != null ? [var.global_table_witness] : []

    content {
      region_name = global_table_witness.value.region_name
    }
  }

  dynamic "import_table" {
    for_each = var.import_table != null ? [var.import_table] : []

    content {
      input_format           = import_table.value.input_format
      input_compression_type = import_table.value.input_compression_type

      dynamic "input_format_options" {
        for_each = import_table.value.input_format_options != null ? [import_table.value.input_format_options] : []

        content {
          dynamic "csv" {
            for_each = input_format_options.value.csv != null ? [input_format_options.value.csv] : []

            content {
              delimiter   = csv.value.delimiter
              header_list = csv.value.header_list
            }
          }
        }
      }

      s3_bucket_source {
        bucket       = import_table.value.s3_bucket_source.bucket
        bucket_owner = import_table.value.s3_bucket_source.bucket_owner
        key_prefix   = import_table.value.s3_bucket_source.key_prefix
      }
    }
  }

  dynamic "on_demand_throughput" {
    for_each = var.on_demand_throughput != null ? [var.on_demand_throughput] : []

    content {
      max_read_request_units  = on_demand_throughput.value.max_read_request_units
      max_write_request_units = on_demand_throughput.value.max_write_request_units
    }
  }

  dynamic "warm_throughput" {
    for_each = var.warm_throughput != null ? [var.warm_throughput] : []

    content {
      read_units_per_second  = warm_throughput.value.read_units_per_second
      write_units_per_second = warm_throughput.value.write_units_per_second
    }
  }

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []

    content {
      create = timeouts.value.create
      update = timeouts.value.update
      delete = timeouts.value.delete
    }
  }

  tags = merge(
    var.tags,
    {
      "Name" = format("%s", var.name)
    },
  )

  lifecycle {
    precondition {
      condition     = !local.provisioned || (var.read_capacity != null && var.write_capacity != null)
      error_message = "read_capacity and write_capacity are required when billing_mode is PROVISIONED."
    }

    precondition {
      condition     = !var.autoscaling.enabled || local.provisioned
      error_message = "autoscaling.enabled requires billing_mode PROVISIONED."
    }

    precondition {
      condition     = local.restore_gsi_valid
      error_message = "global_secondary_indexes must be empty when a restore_* input is set: a restored table brings back the source table's indexes. Adopt them after the restore."
    }

    precondition {
      condition     = local.mrsc_valid
      error_message = "Multi-Region Strong Consistency requires either two replicas, or one replica and global_table_witness, all with consistency_mode STRONG. global_table_witness requires exactly one STRONG replica."
    }

    precondition {
      condition     = local.replica_capacity_valid
      error_message = "Replicas on a PROVISIONED table require autoscaling.enabled with autoscaling.write set, and an autoscaling object with write set on every global secondary index: DynamoDB rejects fixed-capacity tables and indexes in a global table."
    }

    precondition {
      condition     = local.gsi_autoscaling_valid
      error_message = "A global_secondary_indexes autoscaling block requires autoscaling.enabled = true, or remove the block."
    }

    precondition {
      condition     = local.stream_policy_valid
      error_message = "The stream resource policy inputs require stream_enabled = true."
    }

    precondition {
      condition     = local.replica_stream_valid
      error_message = "Replicas with eventual consistency require stream_enabled = true and stream_view_type = \"NEW_AND_OLD_IMAGES\"."
    }

    ignore_changes = [read_capacity, write_capacity]
  }
}
