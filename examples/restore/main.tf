provider "aws" {
  region = "eu-west-1"
}

resource "random_pet" "this" {
  length = 2
}

locals {
  name = "my-table-${random_pet.this.id}"
  tags = {
    Terraform   = "true"
    Environment = "staging"
  }
}

# Source table with point-in-time recovery
module "source_table" {
  source = "../../"

  name                        = local.name
  hash_key                    = "id"
  deletion_protection_enabled = false

  attributes = {
    id = "S"
  }

  point_in_time_recovery = {}

  tags = local.tags
}

# A restored table brings back the source table's indexes, so `global_secondary_indexes` stays empty

module "restored_by_name" {
  source = "../../"

  name                        = "${local.name}-by-name"
  deletion_protection_enabled = false
  restore_source_name         = module.source_table.dynamodb_table_name
  restore_to_latest_time      = true

  tags = local.tags
}

# Pass `-var restore_date_time=<RFC 3339 time>` to restore to a point in time instead of the latest one
module "restored_by_arn" {
  source = "../../"

  name                        = "${local.name}-by-arn"
  deletion_protection_enabled = false
  restore_source_table_arn    = module.source_table.dynamodb_table_arn
  restore_date_time           = var.restore_date_time
  restore_to_latest_time      = var.restore_date_time == null ? true : null

  tags = local.tags
}

# Pass `-var backup_arn=<ARN of an on-demand backup>` to restore a backup
module "restored_from_backup" {
  source = "../../"

  create = var.backup_arn != null

  name                        = "${local.name}-from-backup"
  deletion_protection_enabled = false
  restore_backup_arn          = var.backup_arn

  tags = local.tags
}
