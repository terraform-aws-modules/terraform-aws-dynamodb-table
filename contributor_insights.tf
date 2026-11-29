resource "aws_dynamodb_contributor_insights" "this" {
  count = var.create && var.contributor_insights != null ? 1 : 0

  region     = var.region
  table_name = local.table.name
  mode       = var.contributor_insights.mode
}

resource "aws_dynamodb_contributor_insights" "gsi" {
  for_each = { for k, v in local.global_secondary_indexes : k => v.contributor_insights if v.contributor_insights != null }

  region     = var.region
  table_name = local.gsi[each.key].table_name
  index_name = local.gsi[each.key].index_name
  mode       = each.value.mode
}
