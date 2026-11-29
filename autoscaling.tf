locals {
  autoscaling_read  = var.create && var.autoscaling.enabled ? var.autoscaling.read : null
  autoscaling_write = var.create && var.autoscaling.enabled ? var.autoscaling.write : null

  # Indexes whose read or write capacity is autoscaled
  index_autoscaling_read  = { for k, v in local.gsi_autoscaled : k => v if v.autoscaling.read != null }
  index_autoscaling_write = { for k, v in local.gsi_autoscaled : k => v if v.autoscaling.write != null }
}

resource "aws_appautoscaling_target" "table_read" {
  count = local.autoscaling_read != null ? 1 : 0

  region             = var.region
  max_capacity       = local.autoscaling_read.max_capacity
  min_capacity       = local.autoscaling_read.min_capacity != null ? local.autoscaling_read.min_capacity : var.read_capacity
  resource_id        = "table/${local.table.name}"
  scalable_dimension = "dynamodb:table:ReadCapacityUnits"
  service_namespace  = "dynamodb"
  tags               = var.tags
}

resource "aws_appautoscaling_policy" "table_read_policy" {
  count = local.autoscaling_read != null ? 1 : 0

  region             = var.region
  name               = "DynamoDBReadCapacityUtilization:${aws_appautoscaling_target.table_read[0].resource_id}"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.table_read[0].resource_id
  scalable_dimension = aws_appautoscaling_target.table_read[0].scalable_dimension
  service_namespace  = aws_appautoscaling_target.table_read[0].service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "DynamoDBReadCapacityUtilization"
    }

    scale_in_cooldown  = coalesce(local.autoscaling_read.scale_in_cooldown, var.autoscaling.defaults.scale_in_cooldown)
    scale_out_cooldown = coalesce(local.autoscaling_read.scale_out_cooldown, var.autoscaling.defaults.scale_out_cooldown)
    target_value       = coalesce(local.autoscaling_read.target_value, var.autoscaling.defaults.target_value)
  }
}

resource "aws_appautoscaling_target" "table_write" {
  count = local.autoscaling_write != null ? 1 : 0

  region             = var.region
  max_capacity       = local.autoscaling_write.max_capacity
  min_capacity       = local.autoscaling_write.min_capacity != null ? local.autoscaling_write.min_capacity : var.write_capacity
  resource_id        = "table/${local.table.name}"
  scalable_dimension = "dynamodb:table:WriteCapacityUnits"
  service_namespace  = "dynamodb"
  tags               = var.tags
}

resource "aws_appautoscaling_policy" "table_write_policy" {
  count = local.autoscaling_write != null ? 1 : 0

  region             = var.region
  name               = "DynamoDBWriteCapacityUtilization:${aws_appautoscaling_target.table_write[0].resource_id}"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.table_write[0].resource_id
  scalable_dimension = aws_appautoscaling_target.table_write[0].scalable_dimension
  service_namespace  = aws_appautoscaling_target.table_write[0].service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "DynamoDBWriteCapacityUtilization"
    }

    scale_in_cooldown  = coalesce(local.autoscaling_write.scale_in_cooldown, var.autoscaling.defaults.scale_in_cooldown)
    scale_out_cooldown = coalesce(local.autoscaling_write.scale_out_cooldown, var.autoscaling.defaults.scale_out_cooldown)
    target_value       = coalesce(local.autoscaling_write.target_value, var.autoscaling.defaults.target_value)
  }
}

resource "aws_appautoscaling_target" "index_read" {
  for_each = local.index_autoscaling_read

  region             = var.region
  max_capacity       = each.value.autoscaling.read.max_capacity
  min_capacity       = each.value.autoscaling.read.min_capacity != null ? each.value.autoscaling.read.min_capacity : each.value.read_capacity
  resource_id        = "table/${aws_dynamodb_global_secondary_index.autoscaled[each.key].table_name}/index/${aws_dynamodb_global_secondary_index.autoscaled[each.key].index_name}"
  scalable_dimension = "dynamodb:index:ReadCapacityUnits"
  service_namespace  = "dynamodb"
  tags               = var.tags
}

resource "aws_appautoscaling_policy" "index_read_policy" {
  for_each = local.index_autoscaling_read

  region             = var.region
  name               = "DynamoDBReadCapacityUtilization:${aws_appautoscaling_target.index_read[each.key].resource_id}"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.index_read[each.key].resource_id
  scalable_dimension = aws_appautoscaling_target.index_read[each.key].scalable_dimension
  service_namespace  = aws_appautoscaling_target.index_read[each.key].service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "DynamoDBReadCapacityUtilization"
    }

    scale_in_cooldown  = coalesce(each.value.autoscaling.read.scale_in_cooldown, var.autoscaling.defaults.scale_in_cooldown)
    scale_out_cooldown = coalesce(each.value.autoscaling.read.scale_out_cooldown, var.autoscaling.defaults.scale_out_cooldown)
    target_value       = coalesce(each.value.autoscaling.read.target_value, var.autoscaling.defaults.target_value)
  }
}

resource "aws_appautoscaling_target" "index_write" {
  for_each = local.index_autoscaling_write

  region             = var.region
  max_capacity       = each.value.autoscaling.write.max_capacity
  min_capacity       = each.value.autoscaling.write.min_capacity != null ? each.value.autoscaling.write.min_capacity : each.value.write_capacity
  resource_id        = "table/${aws_dynamodb_global_secondary_index.autoscaled[each.key].table_name}/index/${aws_dynamodb_global_secondary_index.autoscaled[each.key].index_name}"
  scalable_dimension = "dynamodb:index:WriteCapacityUnits"
  service_namespace  = "dynamodb"
  tags               = var.tags
}

resource "aws_appautoscaling_policy" "index_write_policy" {
  for_each = local.index_autoscaling_write

  region             = var.region
  name               = "DynamoDBWriteCapacityUtilization:${aws_appautoscaling_target.index_write[each.key].resource_id}"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.index_write[each.key].resource_id
  scalable_dimension = aws_appautoscaling_target.index_write[each.key].scalable_dimension
  service_namespace  = aws_appautoscaling_target.index_write[each.key].service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "DynamoDBWriteCapacityUtilization"
    }

    scale_in_cooldown  = coalesce(each.value.autoscaling.write.scale_in_cooldown, var.autoscaling.defaults.scale_in_cooldown)
    scale_out_cooldown = coalesce(each.value.autoscaling.write.scale_out_cooldown, var.autoscaling.defaults.scale_out_cooldown)
    target_value       = coalesce(each.value.autoscaling.write.target_value, var.autoscaling.defaults.target_value)
  }
}
