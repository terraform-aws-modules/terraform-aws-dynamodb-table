# Upgrade from v5.x to v6.x

Please consult the `examples` directory for reference example configurations. If you find a bug, please open an issue with supporting configuration to reproduce.

## Upgrade steps

1. Require AWS provider `6.58` or later.
2. Rewrite the module call: see [Upgrade Migrations](#upgrade-migrations) for complete before and after examples, and the lists below for every renamed and removed input.
3. Add an `import` block for every existing global secondary index, as shown in [Adopt the existing indexes](#adopt-the-existing-indexes).
4. For a global table with eventual consistency, set `stream_enabled = true` and `stream_view_type = "NEW_AND_OLD_IMAGES"`.
5. Run `terraform plan`. Expect the indexes to be imported, and in-place updates only: deletion protection turning on (set `deletion_protection_enabled = false` to keep it off), tags added to autoscaling targets, and a whitespace-only change to a resource policy. Nothing should be created, destroyed or replaced.
6. Apply, then remove the `import` blocks.

If the apply fails with `Attempting to create an index which already exists`, an `import` block is missing or has the wrong address. The table and its indexes are left unchanged: add the block and apply again.

## List of backwards incompatible changes

- The minimum supported AWS provider version is now `6.58`. The minimum Terraform version stays `1.5.7`.
- Global secondary indexes are now standalone `aws_dynamodb_global_secondary_index` resources instead of inline blocks of the table. Each existing index must be adopted at its new address, `module.<name>.aws_dynamodb_global_secondary_index.this["<key>"]`, before the first apply of v6, with a root module `import` block whose `id` is `"<table name>,<index name>"`. Without it the apply fails because the index already exists; the table and its indexes are left as they were, so add the `import` blocks and apply again. The key is the map key of the index in `global_secondary_indexes`; it must equal the old index name to keep the autoscaling resources of the index. An index that is autoscaled (see `autoscaling` below) lives at `autoscaled["<key>"]` instead. See [Adopt the existing indexes](#adopt-the-existing-indexes).
- `create_table` is renamed `create`.
- `attributes` is a map of attribute name to type, such as `{ id = "S" }`, instead of a list of `{ name, type }` objects.
- `global_secondary_indexes` and `local_secondary_indexes` are maps instead of lists. `hash_key` and `range_key` of an index are replaced by the lists `hash_keys` and `range_keys`, such as `hash_keys = ["title"]`, which also take multi-attribute keys.
- Settings that were spread over several inputs are grouped into one object: `ttl`, `point_in_time_recovery`, `server_side_encryption` and `autoscaling`.
- `replica_regions` is renamed `replicas`, and is a map keyed by Region instead of a list with `region_name`: `[{ region_name = "us-east-1" }]` becomes `{ us-east-1 = {} }`.
- Replicas with eventual consistency (the default) require `stream_enabled = true` and `stream_view_type = "NEW_AND_OLD_IMAGES"`, and the plan fails otherwise. DynamoDB already turns that stream on for a global table, so a 5.x configuration without it showed a diff on every plan.
- `import_table` takes its bucket settings under `s3_bucket_source`.
- `resource_policy` is replaced by `source_resource_policy_documents`, and the resource policy now applies to the table and to every replica.
- `ignore_changes_global_secondary_index` is removed. The table with that setting (`autoscaled_gsi_ignore`) no longer exists; index capacity changes made by autoscaling are ignored per index.
- Several defaults changed, listed below.
- Outputs of a module with `create = false` are `null` (or an empty map) instead of empty strings.

## Additional changes

### Added

- `restore_backup_arn`, to restore a table from a DynamoDB backup.
- `contributor_insights`, and `contributor_insights` on each global secondary index.
- `kinesis_streaming_destinations`.
- `resource_policy_statements`, `override_resource_policy_documents` and the stream equivalents `stream_resource_policy_statements`, `source_stream_resource_policy_documents` and `override_stream_resource_policy_documents`. Stream policies require `stream_enabled = true`.
- `autoscaling.defaults`, and autoscaling settings per index in `global_secondary_indexes[*].autoscaling`.
- Outputs `dynamodb_table_name`, `dynamodb_table_global_secondary_indexes` and `dynamodb_table_resource_policy_revision_id`.

### Modified

- `replica_regions` is now `replicas`. `propagate_tags` and `deletion_protection_enabled` of a replica default to `true`; they were unset, which left the provider defaults.
- `ttl_enabled` and `ttl_attribute_name` are now `ttl = { enabled, attribute_name }`. The block is only sent when `ttl` is set. To disable TTL, set `enabled = false` and keep the same `attribute_name`.
- `point_in_time_recovery_enabled` and `point_in_time_recovery_period_in_days` are now `point_in_time_recovery = { enabled, recovery_period_in_days }`.
- `server_side_encryption_enabled` and `server_side_encryption_kms_key_arn` are now `server_side_encryption = { enabled, kms_key_arn }`. When `null`, the table uses an AWS owned key, as before.
- `autoscaling_enabled`, `autoscaling_defaults`, `autoscaling_read` and `autoscaling_write` are now `autoscaling = { enabled, defaults, read, write }`. `autoscaling_indexes` entries move into `global_secondary_indexes[*].autoscaling`, which takes the same `read` and `write` objects as the table: `read_max_capacity` and `read_min_capacity` become `read = { max_capacity, min_capacity }`, likewise for `write`, and the cooldowns and `target_value` move into `read` and `write`. Either can be left out to keep that capacity of the index fixed. An index is autoscaled when both `autoscaling.enabled` and its own `autoscaling` object are set. Autoscaling now requires `billing_mode = "PROVISIONED"`.
- Autoscaling targets of the table and its indexes are tagged with `tags`.
- `attributes` is a map of attribute name to type. The table only declares the attributes of its own keys and of local secondary index keys; every global secondary index key must be listed too, since its type is taken from `attributes`.
- `on_demand_throughput` and `warm_throughput` are typed objects (`max_read_request_units`, `max_write_request_units` and `read_units_per_second`, `write_units_per_second`), `null` by default.
- `import_table`: `bucket`, `bucket_owner` and `key_prefix` move into `import_table.s3_bucket_source`.
- `timeouts` is an object instead of a map. It keeps the old default, `create = "10m"`, `update = "60m"`, `delete = "10m"`; set it to `null` to use the provider defaults.
- `deletion_protection_enabled` defaults to `true`. It defaulted to `null`.
- `read_capacity` and `write_capacity` are only sent when `billing_mode` is `PROVISIONED`.
- The resource policy is applied to the table and to every replica, and `source_resource_policy_documents` replaces `resource_policy`. The placeholder `__DYNAMODB_TABLE_ARN__` is replaced with the ARN of the table or replica the policy is applied to.

### Removed

- `create_table`, `replica_regions`, `ttl_enabled`, `ttl_attribute_name`, `point_in_time_recovery_enabled`, `point_in_time_recovery_period_in_days`, `server_side_encryption_enabled`, `server_side_encryption_kms_key_arn`, `autoscaling_enabled`, `autoscaling_defaults`, `autoscaling_read`, `autoscaling_write`, `autoscaling_indexes`, `resource_policy` and `ignore_changes_global_secondary_index`, each folded into the inputs above.
- No output is removed or renamed.

### Known limitation

Replicas on a `PROVISIONED` table require the write capacity of the table and of every global secondary index to be autoscaled, and the module fails the plan otherwise. A `PROVISIONED` table with autoscaling and replicas also fails when both are created in one apply (hashicorp/terraform-provider-aws#13097). Create the table with `replicas = {}` first, then add the replicas in a second apply. `PAY_PER_REQUEST` tables are not affected.

## Adopt the existing indexes

Add one `import` block per existing index to the root module that calls this module, next to the module call, and keep it until the first apply of v6 has run. The `to` address is `module.<name>.aws_dynamodb_global_secondary_index.this["<key>"]`, or `autoscaled["<key>"]` when the index is autoscaled. The `id` is the table name, a comma, then the name of the index, written as a literal string on Terraform 1.5, which rejects expressions there. The `<key>` must equal the old index name, otherwise the autoscaling resources of the index are replaced.

```hcl
import {
  to = module.dynamodb_table.aws_dynamodb_global_secondary_index.this["TitleIndex"]
  id = "my-table-example,TitleIndex"
}
```

An autoscaled index is adopted at `autoscaled` instead:

```hcl
import {
  to = module.dynamodb_table.aws_dynamodb_global_secondary_index.autoscaled["TitleIndex"]
  id = "my-table-example,TitleIndex"
}
```

Terraform 1.7 and later accept `for_each` on an `import` block, which covers many indexes with one block. Plain blocks, one per index, work on Terraform 1.5 and later.

```hcl
import {
  for_each = toset(["TitleIndex", "AgeIndex"])

  to = module.dynamodb_table.aws_dynamodb_global_secondary_index.this[each.key]
  id = "my-table-example,${each.key}"
}
```

## Convert the 5.x lists

A configuration that builds the 5.x lists of attributes and global secondary indexes can turn them into the 6.x maps with `for` expressions. The index map key is the index name, which keeps the address that the `import` blocks use.

```hcl
locals {
  # The 5.x lists of attributes and global secondary indexes
  attrs = [
    { name = "id", type = "N" },
    { name = "title", type = "S" },
    { name = "age", type = "N" },
  ]
  indexes = [
    { name = "TitleIndex", hash_key = "title", range_key = "age", projection_type = "INCLUDE", non_key_attributes = ["id"] },
    { name = "AgeIndex", hash_key = "age", projection_type = "KEYS_ONLY" },
  ]
}

module "dynamodb_table" {
  source = "terraform-aws-modules/dynamodb-table/aws"

  name     = "my-table"
  hash_key = "id"

  attributes = { for a in local.attrs : a.name => a.type }

  global_secondary_indexes = {
    for idx in local.indexes : idx.name => {
      hash_keys          = [idx.hash_key]
      range_keys         = try(idx.range_key, null) != null ? [idx.range_key] : []
      projection_type    = idx.projection_type
      non_key_attributes = try(idx.non_key_attributes, null)
    }
  }
}
```

## Upgrade Migrations

The Before blocks are the module calls of the 5.x `basic`, `autoscaling` and `global-tables` examples; the After blocks are the same calls rewritten for 6.x. Use the registry `source` of the module in your own configuration.

### Basic

#### Before 5.x

```hcl
module "dynamodb_table" {
  source = "../../"

  name                        = "my-table-${random_pet.this.id}"
  hash_key                    = "id"
  range_key                   = "title"
  table_class                 = "STANDARD"
  deletion_protection_enabled = false

  attributes = [
    {
      name = "id"
      type = "N"
    },
    {
      name = "title"
      type = "S"
    },
    {
      name = "age"
      type = "N"
    }
  ]

  global_secondary_indexes = [
    {
      name               = "TitleIndex"
      hash_key           = "title"
      range_key          = "age"
      projection_type    = "INCLUDE"
      non_key_attributes = ["id"]

      on_demand_throughput = {
        max_write_request_units = 1
        max_read_request_units  = 1
      }
    }
  ]

  on_demand_throughput = {
    max_read_request_units  = 1
    max_write_request_units = 1
  }

  resource_policy = <<POLICY
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowDummyRoleAccess",
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::222222222222:role/DummyRole"
      },
      "Action": "dynamodb:GetItem",
      "Resource": "__DYNAMODB_TABLE_ARN__"
    }
  ]
}
POLICY

  tags = {
    Terraform   = "true"
    Environment = "staging"
  }
}
```

#### After 6.x

```hcl
data "aws_caller_identity" "current" {}

module "dynamodb_table" {
  source = "../../"

  name                        = "my-table-${random_pet.this.id}"
  hash_key                    = "id"
  range_key                   = "title"
  table_class                 = "STANDARD"
  deletion_protection_enabled = false

  attributes = {
    id    = "N"
    title = "S"
    age   = "N"
  }

  global_secondary_indexes = {
    TitleIndex = {
      hash_keys          = ["title"]
      range_keys         = ["age"]
      projection_type    = "INCLUDE"
      non_key_attributes = ["id"]

      on_demand_throughput = {
        max_write_request_units = 1
        max_read_request_units  = 1
      }
    }
  }

  on_demand_throughput = {
    max_read_request_units  = 1
    max_write_request_units = 1
  }

  source_resource_policy_documents = [<<POLICY
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowDummyRoleAccess",
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
      },
      "Action": "dynamodb:GetItem",
      "Resource": "__DYNAMODB_TABLE_ARN__"
    }
  ]
}
POLICY
  ]

  tags = {
    Terraform   = "true"
    Environment = "staging"
  }
}
```

### Autoscaling

#### Before 5.x

```hcl
module "dynamodb_table" {
  source = "../../"

  name                                  = "my-table-${random_pet.this.id}"
  hash_key                              = "id"
  range_key                             = "title"
  billing_mode                          = "PROVISIONED"
  read_capacity                         = 5
  write_capacity                        = 5
  autoscaling_enabled                   = true
  ignore_changes_global_secondary_index = true

  autoscaling_read = {
    scale_in_cooldown  = 50
    scale_out_cooldown = 40
    target_value       = 45
    max_capacity       = 10
  }

  autoscaling_write = {
    scale_in_cooldown  = 50
    scale_out_cooldown = 40
    target_value       = 45
    max_capacity       = 10
  }

  autoscaling_indexes = {
    TitleIndex = {
      read_max_capacity  = 30
      read_min_capacity  = 10
      write_max_capacity = 30
      write_min_capacity = 10
    }
  }

  attributes = [
    {
      name = "id"
      type = "N"
    },
    {
      name = "title"
      type = "S"
    },
    {
      name = "age"
      type = "N"
    }
  ]

  global_secondary_indexes = [
    {
      name               = "TitleIndex"
      hash_key           = "title"
      range_key          = "age"
      projection_type    = "INCLUDE"
      non_key_attributes = ["id"]
      write_capacity     = 10
      read_capacity      = 10
    }
  ]

  tags = {
    Terraform   = "true"
    Environment = "staging"
  }
}
```

#### After 6.x

```hcl
module "dynamodb_table" {
  source = "../../"

  name           = "my-table-${random_pet.this.id}"
  hash_key       = "id"
  range_key      = "title"
  billing_mode   = "PROVISIONED"
  read_capacity  = 5
  write_capacity = 5

  autoscaling = {
    enabled = true

    read = {
      scale_in_cooldown  = 50
      scale_out_cooldown = 40
      target_value       = 45
      max_capacity       = 10
    }

    write = {
      scale_in_cooldown  = 50
      scale_out_cooldown = 40
      target_value       = 45
      max_capacity       = 10
    }
  }

  attributes = {
    id    = "N"
    title = "S"
    age   = "N"
  }

  global_secondary_indexes = {
    TitleIndex = {
      hash_keys          = ["title"]
      range_keys         = ["age"]
      projection_type    = "INCLUDE"
      non_key_attributes = ["id"]
      write_capacity     = 10
      read_capacity      = 10

      autoscaling = {
        read  = { min_capacity = 10, max_capacity = 30 }
        write = { min_capacity = 10, max_capacity = 30 }
      }
    }
  }

  tags = {
    Terraform   = "true"
    Environment = "staging"
  }
}
```

### Global tables

#### Before 5.x

```hcl
module "dynamodb_table" {
  source = "../../"

  name             = "my-table-${random_pet.this.id}"
  hash_key         = "id"
  range_key        = "title"
  stream_enabled   = true
  stream_view_type = "NEW_AND_OLD_IMAGES"

  server_side_encryption_enabled     = true
  server_side_encryption_kms_key_arn = aws_kms_key.primary.arn

  attributes = [
    {
      name = "id"
      type = "N"
    },
    {
      name = "title"
      type = "S"
    },
    {
      name = "age"
      type = "N"
    }
  ]

  global_secondary_indexes = [
    {
      name               = "TitleIndex"
      hash_key           = "title"
      range_key          = "age"
      projection_type    = "INCLUDE"
      non_key_attributes = ["id"]
    }
  ]

  replica_regions = [{
    region_name            = "us-east-1"
    kms_key_arn            = aws_kms_key.secondary.arn
    propagate_tags         = true
    point_in_time_recovery = true
  }]

  tags = local.tags
}
```

#### After 6.x

```hcl
module "dynamodb_table" {
  source = "../../"

  name             = "my-table-${random_pet.this.id}"
  hash_key         = "id"
  range_key        = "title"
  stream_enabled   = true
  stream_view_type = "NEW_AND_OLD_IMAGES"

  server_side_encryption = {
    kms_key_arn = aws_kms_key.primary.arn
  }

  attributes = {
    id    = "N"
    title = "S"
    age   = "N"
  }

  global_secondary_indexes = {
    TitleIndex = {
      hash_keys          = ["title"]
      range_keys         = ["age"]
      projection_type    = "INCLUDE"
      non_key_attributes = ["id"]
    }
  }

  replicas = {
    us-east-1 = {
      kms_key_arn            = aws_kms_key.secondary.arn
      propagate_tags         = true
      point_in_time_recovery = true
    }
  }

  tags = local.tags
}
```
