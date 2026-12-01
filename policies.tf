locals {
  replica_regions = toset(keys(var.replicas))
  # Keyed by the configured Region names so for_each keys are known at plan time
  replicas = { for r in try(local.table.replica, []) : r.region_name => r }
}

################################################################################
# Resource Policy - Table and Replicas
################################################################################

locals {
  create_resource_policy = var.create && (var.resource_policy_statements != null || length(var.source_resource_policy_documents) > 0 || length(var.override_resource_policy_documents) > 0)
}

data "aws_iam_policy_document" "resource_policy" {
  count = local.create_resource_policy ? 1 : 0

  source_policy_documents   = var.source_resource_policy_documents
  override_policy_documents = var.override_resource_policy_documents

  dynamic "statement" {
    for_each = var.resource_policy_statements != null ? var.resource_policy_statements : {}

    content {
      sid           = coalesce(statement.value.sid, statement.key)
      actions       = statement.value.actions
      not_actions   = statement.value.not_actions
      effect        = statement.value.effect
      resources     = statement.value.resources == null && statement.value.not_resources == null ? ["__DYNAMODB_TABLE_ARN__"] : statement.value.resources
      not_resources = statement.value.not_resources

      dynamic "principals" {
        for_each = statement.value.principals

        content {
          type        = principals.value.type
          identifiers = principals.value.identifiers
        }
      }

      dynamic "condition" {
        for_each = statement.value.condition

        content {
          test     = condition.value.test
          variable = condition.value.variable
          values   = condition.value.values
        }
      }
    }
  }
}

resource "aws_dynamodb_resource_policy" "this" {
  count = local.create_resource_policy ? 1 : 0

  region       = var.region
  resource_arn = local.table.arn
  policy       = replace(data.aws_iam_policy_document.resource_policy[0].json, "__DYNAMODB_TABLE_ARN__", local.table.arn)
}

resource "aws_dynamodb_resource_policy" "replica" {
  for_each = local.create_resource_policy ? local.replica_regions : toset([])

  region       = each.key
  resource_arn = local.replicas[each.key].arn
  policy       = replace(data.aws_iam_policy_document.resource_policy[0].json, "__DYNAMODB_TABLE_ARN__", local.replicas[each.key].arn)
}

################################################################################
# Resource Policy - Stream and Replica Streams
################################################################################

locals {
  create_stream_resource_policy = var.create && (var.stream_resource_policy_statements != null || length(var.source_stream_resource_policy_documents) > 0 || length(var.override_stream_resource_policy_documents) > 0)
}

data "aws_iam_policy_document" "stream_resource_policy" {
  count = local.create_stream_resource_policy ? 1 : 0

  source_policy_documents   = var.source_stream_resource_policy_documents
  override_policy_documents = var.override_stream_resource_policy_documents

  dynamic "statement" {
    for_each = var.stream_resource_policy_statements != null ? var.stream_resource_policy_statements : {}

    content {
      sid           = coalesce(statement.value.sid, statement.key)
      actions       = statement.value.actions
      not_actions   = statement.value.not_actions
      effect        = statement.value.effect
      resources     = statement.value.resources == null && statement.value.not_resources == null ? ["__DYNAMODB_TABLE_STREAM__"] : statement.value.resources
      not_resources = statement.value.not_resources

      dynamic "principals" {
        for_each = statement.value.principals

        content {
          type        = principals.value.type
          identifiers = principals.value.identifiers
        }
      }

      dynamic "condition" {
        for_each = statement.value.condition

        content {
          test     = condition.value.test
          variable = condition.value.variable
          values   = condition.value.values
        }
      }
    }
  }
}

resource "aws_dynamodb_resource_policy" "stream" {
  count = local.create_stream_resource_policy ? 1 : 0

  region       = var.region
  resource_arn = local.table.stream_arn
  policy       = replace(data.aws_iam_policy_document.stream_resource_policy[0].json, "__DYNAMODB_TABLE_STREAM__", local.table.stream_arn)
}

resource "aws_dynamodb_resource_policy" "replica_stream" {
  for_each = local.create_stream_resource_policy ? local.replica_regions : toset([])

  region       = each.key
  resource_arn = local.replicas[each.key].stream_arn
  policy       = replace(data.aws_iam_policy_document.stream_resource_policy[0].json, "__DYNAMODB_TABLE_STREAM__", local.replicas[each.key].stream_arn)
}
