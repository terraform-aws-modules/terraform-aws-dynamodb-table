locals {
  global_secondary_indexes = {
    for k, v in var.global_secondary_indexes : k => merge(v, {
      name = coalesce(v.name, k)
      key_schema = concat(
        [for name in v.hash_keys : { attribute_name = name, key_type = "HASH" }],
        [for name in v.range_keys : { attribute_name = name, key_type = "RANGE" }],
      )
      # The index follows the table's autoscaling switch; moving an index between the two resources changes its address
      autoscaled = var.autoscaling.enabled && v.autoscaling != null ? v.autoscaling.enabled : false
    }) if var.create
  }

  gsi_autoscaled = { for k, v in local.global_secondary_indexes : k => v if v.autoscaled }
  gsi_plain      = { for k, v in local.global_secondary_indexes : k => v if !v.autoscaled }

  # Resources of both kinds, for the autoscaling targets, contributor insights and outputs
  gsi = merge(aws_dynamodb_global_secondary_index.this, aws_dynamodb_global_secondary_index.autoscaled)
}

resource "aws_dynamodb_global_secondary_index" "this" {
  for_each = local.gsi_plain

  region     = var.region
  table_name = local.table.name
  index_name = each.value.name

  dynamic "key_schema" {
    for_each = each.value.key_schema

    content {
      attribute_name = key_schema.value.attribute_name
      attribute_type = lookup(var.attributes, key_schema.value.attribute_name, null)
      key_type       = key_schema.value.key_type
    }
  }

  projection {
    projection_type    = each.value.projection_type
    non_key_attributes = each.value.non_key_attributes
  }

  dynamic "provisioned_throughput" {
    for_each = local.provisioned ? [each.value] : []

    content {
      read_capacity_units  = provisioned_throughput.value.read_capacity
      write_capacity_units = provisioned_throughput.value.write_capacity
    }
  }

  dynamic "on_demand_throughput" {
    for_each = each.value.on_demand_throughput != null ? [each.value.on_demand_throughput] : []

    content {
      max_read_request_units  = on_demand_throughput.value.max_read_request_units
      max_write_request_units = on_demand_throughput.value.max_write_request_units
    }
  }

  warm_throughput = each.value.warm_throughput

  dynamic "timeouts" {
    for_each = each.value.timeouts != null ? [each.value.timeouts] : []

    content {
      create = timeouts.value.create
      update = timeouts.value.update
      delete = timeouts.value.delete
    }
  }

  lifecycle {
    precondition {
      condition     = alltrue([for k in each.value.key_schema : contains(keys(var.attributes), k.attribute_name)])
      error_message = "Every hash_keys and range_keys attribute of global secondary index ${each.key} must be listed in attributes."
    }

    precondition {
      condition     = !local.provisioned || (each.value.read_capacity != null && each.value.write_capacity != null)
      error_message = "read_capacity and write_capacity of global secondary index ${each.key} are required when billing_mode is PROVISIONED."
    }
  }
}

resource "aws_dynamodb_global_secondary_index" "autoscaled" {
  for_each = local.gsi_autoscaled

  region     = var.region
  table_name = local.table.name
  index_name = each.value.name

  dynamic "key_schema" {
    for_each = each.value.key_schema

    content {
      attribute_name = key_schema.value.attribute_name
      attribute_type = lookup(var.attributes, key_schema.value.attribute_name, null)
      key_type       = key_schema.value.key_type
    }
  }

  projection {
    projection_type    = each.value.projection_type
    non_key_attributes = each.value.non_key_attributes
  }

  dynamic "provisioned_throughput" {
    for_each = local.provisioned ? [each.value] : []

    content {
      read_capacity_units  = provisioned_throughput.value.read_capacity
      write_capacity_units = provisioned_throughput.value.write_capacity
    }
  }

  dynamic "on_demand_throughput" {
    for_each = each.value.on_demand_throughput != null ? [each.value.on_demand_throughput] : []

    content {
      max_read_request_units  = on_demand_throughput.value.max_read_request_units
      max_write_request_units = on_demand_throughput.value.max_write_request_units
    }
  }

  warm_throughput = each.value.warm_throughput

  dynamic "timeouts" {
    for_each = each.value.timeouts != null ? [each.value.timeouts] : []

    content {
      create = timeouts.value.create
      update = timeouts.value.update
      delete = timeouts.value.delete
    }
  }

  lifecycle {
    precondition {
      condition     = alltrue([for k in each.value.key_schema : contains(keys(var.attributes), k.attribute_name)])
      error_message = "Every hash_keys and range_keys attribute of global secondary index ${each.key} must be listed in attributes."
    }

    precondition {
      condition     = !local.provisioned || (each.value.read_capacity != null && each.value.write_capacity != null)
      error_message = "read_capacity and write_capacity of global secondary index ${each.key} are required when billing_mode is PROVISIONED."
    }

    ignore_changes = [provisioned_throughput]
  }
}
