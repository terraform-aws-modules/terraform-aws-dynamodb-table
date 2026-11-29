# AWS DynamoDB Table Terraform module

Terraform module which creates an Amazon DynamoDB table, its indexes, autoscaling, replicas and resource policies.

Upgrading from v5? Follow the [v6 upgrade guide](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/blob/master/docs/UPGRADE-6.0.md): existing global secondary indexes must be imported with `import` blocks before the first apply.

## Available Features

- On-demand (`PAY_PER_REQUEST`) or provisioned (`PROVISIONED`) tables, with a maximum on-demand throughput and warm throughput
- Local secondary indexes, and global secondary indexes as standalone `aws_dynamodb_global_secondary_index` resources
- Application Auto Scaling of the table and of each global secondary index
- Global tables: replicas with eventual consistency, or Multi-Region Strong Consistency with two replicas or one replica and a witness Region
- Resource policies for the table and its stream, applied to every replica as well
- Encryption with an AWS owned, AWS managed or customer managed key
- Point-in-time recovery, Time to Live, deletion protection and table classes
- Restore from a point-in-time recovery point or an on-demand backup, and import from Amazon S3
- CloudWatch Contributor Insights and Kinesis Data Streams destinations

## Usage

### On-demand table with indexes

```hcl
module "dynamodb_table" {
  source = "terraform-aws-modules/dynamodb-table/aws"

  name      = "orders"
  hash_key  = "customer_id"
  range_key = "order_id"

  # Only the keys of the table and its indexes are declared; DynamoDB is schemaless otherwise
  attributes = {
    customer_id = "S"
    order_id    = "S"
    created_at  = "N"
    status      = "S"
  }

  point_in_time_recovery = {}

  ttl = {
    attribute_name = "expires_at"
  }

  # Local secondary indexes can only be created with the table
  local_secondary_indexes = {
    ByCreatedAt = {
      range_key       = "created_at"
      projection_type = "KEYS_ONLY"
    }
  }

  global_secondary_indexes = {
    ByStatus = {
      hash_keys       = ["status"]
      range_keys      = ["created_at"]
      projection_type = "ALL"
    }
  }

  tags = {
    Terraform   = "true"
    Environment = "dev"
  }
}
```

Deletion protection is on by default. Set `deletion_protection_enabled = false` and apply before you destroy the table.

### Provisioned table with autoscaling

```hcl
module "dynamodb_table" {
  source = "terraform-aws-modules/dynamodb-table/aws"

  name     = "orders"
  hash_key = "id"

  attributes = {
    id     = "S"
    status = "S"
  }

  billing_mode   = "PROVISIONED"
  read_capacity  = 5
  write_capacity = 5

  autoscaling = {
    enabled = true

    read = { max_capacity = 100 }

    write = {
      min_capacity = 10
      max_capacity = 50
      target_value = 60
    }
  }

  global_secondary_indexes = {
    ByStatus = {
      hash_keys       = ["status"]
      projection_type = "KEYS_ONLY"
      read_capacity   = 5
      write_capacity  = 5

      autoscaling = {
        read  = { max_capacity = 50 }
        write = { max_capacity = 25 }
      }
    }
  }
}
```

With autoscaling, `read_capacity` and `write_capacity` of the table and of each autoscaled index are only the starting capacity. Terraform then ignores changes to both, those made by autoscaling and edits to the configuration alike, because Terraform cannot choose which ones to ignore based on the inputs. `read` and `write` each create their own autoscaling target, on the table and on an index alike; leave one out and that capacity is not scaled, but it also stops following the configuration: change it with the AWS CLI or console. The minimum capacity defaults to the starting capacity and the target utilization to 70 percent (`autoscaling.defaults`). An index without an `autoscaling` object keeps its fixed capacity. Read [Resource addresses](#resource-addresses) before turning autoscaling on or off for an existing table or index.

### Global table

```hcl
module "dynamodb_table" {
  source = "terraform-aws-modules/dynamodb-table/aws"

  name     = "orders"
  hash_key = "id"

  attributes = {
    id = "S"
  }

  # Required by replicas with eventual consistency
  stream_enabled   = true
  stream_view_type = "NEW_AND_OLD_IMAGES"

  replicas = {
    us-east-1 = {}
    us-west-2 = {}
  }
}
```

Replicas are created in the Regions named by the map keys, and the table itself in the Region of the provider (or `region`). To encrypt with customer managed keys, set `server_side_encryption = { kms_key_arn = ... }` on the table and `kms_key_arn` on every replica, with a key in that replica's Region. A `PROVISIONED` global table needs autoscaling of the write capacity of the table and of every index; see [Global tables](#global-tables).

### Global table with strong consistency

```hcl
module "dynamodb_table" {
  source = "terraform-aws-modules/dynamodb-table/aws"

  name     = "orders"
  hash_key = "id"

  attributes = {
    id = "S"
  }

  replicas = {
    us-east-2 = { consistency_mode = "STRONG" }
  }

  global_table_witness = {
    region_name = "us-west-2"
  }
}
```

Multi-Region Strong Consistency uses exactly three Regions from the same Region set: the table, and either two `STRONG` replicas or one `STRONG` replica and a witness. The example above only works with a provider in `us-east-1`, as it uses the three US Regions. See the [AWS documentation](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/V2globaltables_HowItWorks.html) for the Region sets.

The provider creates `STRONG` replicas without deletion protection, so the plan after the first apply shows each replica removed and added again. Apply once more: deletion protection is turned on in place, and the replica is not replaced.

### Resource policy

```hcl
module "dynamodb_table" {
  source = "terraform-aws-modules/dynamodb-table/aws"

  name     = "orders"
  hash_key = "id"

  attributes = {
    id = "S"
  }

  resource_policy_statements = {
    ReadOnly = {
      actions = ["dynamodb:GetItem", "dynamodb:Query"]
      principals = [{
        type        = "AWS"
        identifiers = ["arn:aws:iam::111122223333:role/reader"]
      }]
    }
  }
}
```

A statement without `resources` applies to the table, and the same policy is applied to every replica. Policy documents passed as JSON in `source_resource_policy_documents` and `override_resource_policy_documents` use the placeholder `__DYNAMODB_TABLE_ARN__` for the table, rewritten for each replica. The `stream_*` inputs do the same for the stream, with `__DYNAMODB_TABLE_STREAM__`.

### Restore and import

A restored or imported table is a new table. Restore the latest recoverable state of an existing table:

```hcl
module "dynamodb_table" {
  source = "terraform-aws-modules/dynamodb-table/aws"

  name = "orders-restored"

  restore_source_name    = "orders"
  restore_to_latest_time = true
}
```

Use `restore_date_time` for an earlier point in time, `restore_source_table_arn` for a table in another Region, or `restore_backup_arn` for an on-demand backup. The restored table takes its keys and indexes from its source, so `hash_key` and `attributes` can be left out; see [Restoring a table](#restoring-a-table) to manage them.

Import CSV, DynamoDB JSON or Amazon Ion data from S3 into a new table:

```hcl
module "dynamodb_table" {
  source = "terraform-aws-modules/dynamodb-table/aws"

  name     = "orders"
  hash_key = "id"

  attributes = {
    id = "S"
  }

  import_table = {
    input_format = "CSV"

    s3_bucket_source = {
      bucket     = "my-export-bucket"
      key_prefix = "orders/"
    }
  }
}
```

## Conditional creation

```hcl
module "dynamodb_table" {
  source = "terraform-aws-modules/dynamodb-table/aws"

  # Creates no resources; outputs are null or empty
  create = false

  name     = "orders"
  hash_key = "id"

  attributes = {
    id = "S"
  }
}
```

## Notes

### Destroying a table

Deletion protection is on by default, on the table and on every replica. Set `deletion_protection_enabled = false` (and `deletion_protection_enabled = false` on each replica), apply, then destroy. DynamoDB accepts a deletion protection change only on its own, so apply it separately from any other change to the table.

A destroy of a table with several global secondary indexes can fail once with `ResourceInUseException: The resource which you are attempting to change is in use` or `unexpected state 'DELETING', wanted target 'ACTIVE'`. Terraform deletes the indexes at the same time, and although the provider waits for the other indexes to be active before each delete, two deletes can still collide. Run `terraform destroy` again.

### Resource addresses

Terraform cannot make `ignore_changes` conditional, so the module has two copies of the table and of the index resource: one that ignores capacity changes made by autoscaling, and one that does not.

| Resource | Without autoscaling | With autoscaling |
| --- | --- | --- |
| Table | `aws_dynamodb_table.this[0]` | `aws_dynamodb_table.autoscaled[0]` |
| Global secondary index | `aws_dynamodb_global_secondary_index.this["<key>"]` | `aws_dynamodb_global_secondary_index.autoscaled["<key>"]` |

Turning autoscaling on or off for an existing table or index changes its address, and without a `moved` block Terraform destroys and recreates it: for an index, DynamoDB then backfills it again. Add a `moved` block to the configuration that calls the module, in the same apply, and keep it until every state has been updated. For a module named `dynamodb_table`, turning autoscaling on:

```hcl
moved {
  from = module.dynamodb_table.aws_dynamodb_table.this[0]
  to   = module.dynamodb_table.aws_dynamodb_table.autoscaled[0]
}

moved {
  from = module.dynamodb_table.aws_dynamodb_global_secondary_index.this["ByStatus"]
  to   = module.dynamodb_table.aws_dynamodb_global_secondary_index.autoscaled["ByStatus"]
}
```

To turn autoscaling off, swap `from` and `to`. Every index whose autoscaling is switched needs its own block.

### Global tables

- Replicas with eventual consistency, the default, require `stream_enabled = true` and `stream_view_type = "NEW_AND_OLD_IMAGES"`, and the plan fails without them. DynamoDB would turn the stream on anyway and every later plan would try to turn it off.
- DynamoDB rejects disabling the stream in the same apply that removes the last replica (hashicorp/terraform-provider-aws#34450). Remove the replicas first, then disable the stream in a second apply.
- DynamoDB rejects replicas on a `PROVISIONED` table unless the table and every global secondary index are autoscaled (`GSI write capacity should either be Pay-Per-Request or AutoScaled`), so the module fails the plan otherwise. Set `autoscaling.enabled`, `autoscaling.write`, and `autoscaling.write` on each index. `PAY_PER_REQUEST` tables are not affected.
- A `PROVISIONED` table with autoscaling cannot be created together with its replicas (hashicorp/terraform-provider-aws#13097). Create the table with `replicas = {}` first, then add the replicas in a second apply.
- Autoscaling is managed in the main Region only, and DynamoDB copies the settings to the replicas. It creates the autoscaling targets of the replica Regions itself, outside Terraform, and leaves them behind when the table is destroyed. Deregister them in each replica Region after the destroy; this also deletes their scaling policies:

  ```sh
  TABLE=<table name>
  REGION=<replica Region>
  aws application-autoscaling describe-scalable-targets --service-namespace dynamodb --region "$REGION" \
    --query "ScalableTargets[?ResourceId=='table/$TABLE' || starts_with(ResourceId, 'table/$TABLE/')].[ResourceId,ScalableDimension]" \
    --output text |
    while read -r id dim; do
      aws application-autoscaling deregister-scalable-target --service-namespace dynamodb --region "$REGION" \
        --resource-id "$id" --scalable-dimension "$dim"
    done
  ```

- Replicas with strong consistency are created without deletion protection (provider behavior). A second apply turns it on in place.
- `contributor_insights` and `kinesis_streaming_destinations` apply to the main Region only and are not copied to replicas.

### Switching from on-demand to provisioned

Switching `billing_mode` of a table with global secondary indexes from `PAY_PER_REQUEST` to `PROVISIONED` fails with `ProvisionedThroughput must be specified for index`: Terraform updates the table before the indexes, and DynamoDB needs the capacity of every index in the same call. Switch outside Terraform instead:

1. Run `aws dynamodb update-table --billing-mode PROVISIONED --provisioned-throughput ReadCapacityUnits=<n>,WriteCapacityUnits=<n> --global-secondary-index-updates`, with one `Update` entry per index carrying its `ProvisionedThroughput`.
2. Wait for the table to be `ACTIVE`.
3. Set `billing_mode`, `read_capacity`, `write_capacity` and the capacity of each index to the same values. The plan then shows no changes.

Do not turn on autoscaling in the same apply that switches to `PROVISIONED`. The autoscaled table ignores `read_capacity` and `write_capacity`, so the switch sends no capacity and the table starts with as little as 1 write unit (hashicorp/terraform-provider-aws#38100). Switch with `autoscaling.enabled = false` first, then turn autoscaling on with the `moved` blocks from [Resource addresses](#resource-addresses) in a second apply.

### Restoring a table

A table restored with any `restore_*` input brings back the global secondary indexes of its source, so `global_secondary_indexes` must be empty. To manage the restored indexes:

1. Remove `restore_backup_arn`, `restore_source_name` and `restore_source_table_arn`. Keep `restore_date_time` and `restore_to_latest_time`, which would replace the table if removed.
2. Add the indexes to `global_secondary_indexes`.
3. Import each one with an `import` block whose `to` is `module.<name>.aws_dynamodb_global_secondary_index.this["<key>"]` (or `autoscaled["<key>"]`) and whose `id` is `"<table name>,<index name>"`.

Tags are not applied to a restored table until a second apply (provider behavior). `restore_backup_arn` does not accept AWS Backup recovery point ARNs (hashicorp/terraform-provider-aws#50490).

### Importing from S3

The import runs only when the table is created. Changing `import_table.s3_bucket_source` later replaces the table, and the other `import_table` settings have no effect on an existing table. Tags are not applied to an imported table until a second apply (provider behavior).

### Warm throughput

The provider requires at least 12000 read and 4000 write units per second, and AWS does not allow lowering `warm_throughput` once it is raised. Setting the table's `warm_throughput` to the default values (12000 read and 4000 write units per second) shows a diff on every plan, because the service does not return them: use higher values or leave it unset. An index's `warm_throughput` is not affected.

### Changing the type of a key attribute

Changing the `type` of a key attribute in `attributes` on an existing table plans no changes, and the table keeps the old type. DynamoDB cannot change a key type in place, so create a new table instead.

## Module wrappers

Users of this Terraform module can create multiple similar resources by using [`for_each` meta-argument within `module` block](https://www.terraform.io/language/meta-arguments/for_each) which became available in Terraform 0.13.

Users of Terragrunt can achieve similar results by using modules provided in the [wrappers](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/tree/master/wrappers) directory, if they prefer to reduce amount of configuration files.

<!-- BEGIN_KNOWN_LIMITATIONS -->
## Known limitations (Terraform/OpenTofu, not this module)

A few requests come up again and again and cannot be implemented by this
module, or by any module: Terraform requires `lifecycle` arguments to be
literal values inside the resource block.
[hashicorp/terraform#18367](https://github.com/hashicorp/terraform/issues/18367)
has been open since 2018,
[#22544](https://github.com/hashicorp/terraform/issues/22544) since 2019, and
[opentofu/opentofu#1329](https://github.com/opentofu/opentofu/issues/1329) is
the same request for OpenTofu.

- **DynamoDB read and write capacity reverts on every plan** - Native options:
  switch the table to `PAY_PER_REQUEST` billing, or set
  `autoscaling = { enabled = true, ... }` (an existing table moves to a new
  state address, so add a `moved` block).
- **terraform destroy deleted a DynamoDB table** - Native option: set
  `deletion_protection_enabled = true` and turn on `point_in_time_recovery`,
  both of which this module already exposes.

[Compliance.tf](https://compliance.tf/?utm_source=github&utm_medium=readme&utm_campaign=known-limitations) serves this module with
these rules applied at download time, on top of whatever your organization
already has enabled there. Inputs and outputs do not change; the `source` line
does. Drop the `version` argument and pin the release you use by adding
`&version=` and that release number to the URL. To get started, register a free
compliance.tf account and configure an access token:

    source = "https://registry.compliance.tf/terraform-aws-modules/dynamodb-table/aws?add_rules=lifecycle_ignore_autoscaling_changes,lifecycle_prevent_destroy_data"

The full workaround for each item above, and the exact diff each rule makes,
are in the [compliance.tf docs for this module](https://compliance.tf/docs/workarounds/terraform-aws-dynamodb-table/?utm_source=github&utm_medium=readme&utm_campaign=known-limitations). To preview a
diff without an account, open this module in the
[Rules Playground](https://registry.compliance.tf/playground?module=terraform-aws-modules/dynamodb-table/aws&rules=lifecycle_ignore_autoscaling_changes,lifecycle_prevent_destroy_data).

Disclosure: written by this module's maintainer, who also builds
[compliance.tf](https://compliance.tf/?utm_source=github&utm_medium=readme&utm_campaign=known-limitations).
<!-- END_KNOWN_LIMITATIONS -->

## Examples

- [Basic example](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/tree/master/examples/basic)
- [Autoscaling example](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/tree/master/examples/autoscaling)
- [Global tables example](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/tree/master/examples/global-tables)
- [Strong consistency global table example](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/tree/master/examples/global-table-strong-consistency)
- [S3 import examples](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/tree/master/examples/s3-import)
- [Restore example](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/tree/master/examples/restore)

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.5.7 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.58 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.58 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_appautoscaling_policy.index_read_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/appautoscaling_policy) | resource |
| [aws_appautoscaling_policy.index_write_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/appautoscaling_policy) | resource |
| [aws_appautoscaling_policy.table_read_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/appautoscaling_policy) | resource |
| [aws_appautoscaling_policy.table_write_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/appautoscaling_policy) | resource |
| [aws_appautoscaling_target.index_read](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/appautoscaling_target) | resource |
| [aws_appautoscaling_target.index_write](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/appautoscaling_target) | resource |
| [aws_appautoscaling_target.table_read](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/appautoscaling_target) | resource |
| [aws_appautoscaling_target.table_write](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/appautoscaling_target) | resource |
| [aws_dynamodb_contributor_insights.gsi](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_contributor_insights) | resource |
| [aws_dynamodb_contributor_insights.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_contributor_insights) | resource |
| [aws_dynamodb_global_secondary_index.autoscaled](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_global_secondary_index) | resource |
| [aws_dynamodb_global_secondary_index.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_global_secondary_index) | resource |
| [aws_dynamodb_kinesis_streaming_destination.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_kinesis_streaming_destination) | resource |
| [aws_dynamodb_resource_policy.replica](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_resource_policy) | resource |
| [aws_dynamodb_resource_policy.replica_stream](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_resource_policy) | resource |
| [aws_dynamodb_resource_policy.stream](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_resource_policy) | resource |
| [aws_dynamodb_resource_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_resource_policy) | resource |
| [aws_dynamodb_table.autoscaled](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_table) | resource |
| [aws_dynamodb_table.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_table) | resource |
| [aws_iam_policy_document.resource_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.stream_resource_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_attributes"></a> [attributes](#input\_attributes) | Key attributes, as a map of attribute name to type: `S` (string), `N` (number) or `B` (binary). List the table keys, the local secondary index sort keys and every global secondary index key. List key attributes only: DynamoDB takes no schema for the other attributes of an item | `map(string)` | `{}` | no |
| <a name="input_autoscaling"></a> [autoscaling](#input\_autoscaling) | Application Auto Scaling of a `PROVISIONED` table. `read` and `write` each create an autoscaling target for that capacity of the table; leave one out to keep it fixed. `min_capacity` defaults to `read_capacity` or `write_capacity`. `defaults` fills the unset cooldowns (seconds) and target utilization (percent) of the table and its indexes. Each index opts in with its own `autoscaling` object. Managed in the main Region; DynamoDB copies the settings to replicas | <pre>object({<br/>    enabled = optional(bool, false)<br/>    defaults = optional(object({<br/>      scale_in_cooldown  = optional(number, 0)<br/>      scale_out_cooldown = optional(number, 0)<br/>      target_value       = optional(number, 70)<br/>    }), {})<br/>    read = optional(object({<br/>      max_capacity       = number<br/>      min_capacity       = optional(number)<br/>      scale_in_cooldown  = optional(number)<br/>      scale_out_cooldown = optional(number)<br/>      target_value       = optional(number)<br/>    }))<br/>    write = optional(object({<br/>      max_capacity       = number<br/>      min_capacity       = optional(number)<br/>      scale_in_cooldown  = optional(number)<br/>      scale_out_cooldown = optional(number)<br/>      target_value       = optional(number)<br/>    }))<br/>  })</pre> | `{}` | no |
| <a name="input_billing_mode"></a> [billing\_mode](#input\_billing\_mode) | Billing mode of the table: `PAY_PER_REQUEST` (on-demand) or `PROVISIONED` | `string` | `"PAY_PER_REQUEST"` | no |
| <a name="input_contributor_insights"></a> [contributor\_insights](#input\_contributor\_insights) | Turns on CloudWatch Contributor Insights for the table. `mode` is `ACCESSED_AND_THROTTLED_KEYS` or `THROTTLED_KEYS`. Applies to the main Region only | <pre>object({<br/>    mode = optional(string)<br/>  })</pre> | `null` | no |
| <a name="input_create"></a> [create](#input\_create) | Whether to create the table and its resources. When `false`, the module creates nothing and its outputs are null or empty | `bool` | `true` | no |
| <a name="input_deletion_protection_enabled"></a> [deletion\_protection\_enabled](#input\_deletion\_protection\_enabled) | Whether deletion protection is on. Set it to `false` and apply before destroying the table | `bool` | `true` | no |
| <a name="input_global_secondary_indexes"></a> [global\_secondary\_indexes](#input\_global\_secondary\_indexes) | Global secondary indexes, keyed by index name unless `name` is set, each a standalone `aws_dynamodb_global_secondary_index`. `hash_keys` (1 to 4) and `range_keys` (0 to 4) name the key attributes in order; each must be listed in `attributes`. They are lists, unlike the table's `hash_key` and `range_key`, because an index key can span several attributes. `read_capacity` and `write_capacity` are required when `billing_mode` is `PROVISIONED`. An `autoscaling` object autoscales the index when the top-level `autoscaling.enabled` is `true`, with the same `read` and `write` shape as the table; each creates a target whose minimum capacity defaults to the index capacity, and cooldowns and target default to `autoscaling.defaults`. `contributor_insights` applies to the main Region only | <pre>map(object({<br/>    name               = optional(string)<br/>    hash_keys          = list(string)<br/>    range_keys         = optional(list(string), [])<br/>    projection_type    = string<br/>    non_key_attributes = optional(list(string))<br/>    read_capacity      = optional(number)<br/>    write_capacity     = optional(number)<br/>    on_demand_throughput = optional(object({<br/>      max_read_request_units  = optional(number)<br/>      max_write_request_units = optional(number)<br/>    }))<br/>    warm_throughput = optional(object({<br/>      read_units_per_second  = number<br/>      write_units_per_second = number<br/>    }))<br/>    contributor_insights = optional(object({<br/>      mode = optional(string)<br/>    }))<br/>    autoscaling = optional(object({<br/>      enabled = optional(bool, true)<br/>      read = optional(object({<br/>        max_capacity       = number<br/>        min_capacity       = optional(number)<br/>        scale_in_cooldown  = optional(number)<br/>        scale_out_cooldown = optional(number)<br/>        target_value       = optional(number)<br/>      }))<br/>      write = optional(object({<br/>        max_capacity       = number<br/>        min_capacity       = optional(number)<br/>        scale_in_cooldown  = optional(number)<br/>        scale_out_cooldown = optional(number)<br/>        target_value       = optional(number)<br/>      }))<br/>    }))<br/>    timeouts = optional(object({<br/>      create = optional(string)<br/>      update = optional(string)<br/>      delete = optional(string)<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_global_table_witness"></a> [global\_table\_witness](#input\_global\_table\_witness) | Witness Region of a Multi-Region Strong Consistency global table. Requires exactly one replica with `consistency_mode = "STRONG"` | <pre>object({<br/>    region_name = string<br/>  })</pre> | `null` | no |
| <a name="input_hash_key"></a> [hash\_key](#input\_hash\_key) | Name of the partition (hash) key attribute. Must be listed in `attributes` | `string` | `null` | no |
| <a name="input_import_table"></a> [import\_table](#input\_import\_table) | Imports data from S3 when the table is created. `input_format` is `CSV`, `DYNAMODB_JSON` or `ION`, and `input_compression_type` is `GZIP`, `ZSTD` or `NONE`. Changing `s3_bucket_source` replaces the table; the other settings have no effect on an existing table | <pre>object({<br/>    input_format           = string<br/>    input_compression_type = optional(string)<br/>    input_format_options = optional(object({<br/>      csv = optional(object({<br/>        delimiter   = optional(string)<br/>        header_list = optional(list(string))<br/>      }))<br/>    }))<br/>    s3_bucket_source = object({<br/>      bucket       = string<br/>      bucket_owner = optional(string)<br/>      key_prefix   = optional(string)<br/>    })<br/>  })</pre> | `null` | no |
| <a name="input_kinesis_streaming_destinations"></a> [kinesis\_streaming\_destinations](#input\_kinesis\_streaming\_destinations) | Kinesis data streams that receive item-level changes from the table, keyed by any name. `approximate_creation_date_time_precision` is `MILLISECOND` or `MICROSECOND`. Applies to the main Region only | <pre>map(object({<br/>    stream_arn                               = string<br/>    approximate_creation_date_time_precision = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_local_secondary_indexes"></a> [local\_secondary\_indexes](#input\_local\_secondary\_indexes) | Local secondary indexes, keyed by index name unless `name` is set. Each uses the partition key of the table and its own `range_key`, which must be listed in `attributes`. They can only be created with the table | <pre>map(object({<br/>    name               = optional(string)<br/>    range_key          = string<br/>    projection_type    = string<br/>    non_key_attributes = optional(list(string))<br/>  }))</pre> | `{}` | no |
| <a name="input_name"></a> [name](#input\_name) | Name of the table | `string` | `null` | no |
| <a name="input_on_demand_throughput"></a> [on\_demand\_throughput](#input\_on\_demand\_throughput) | Maximum read and write request units per second of a `PAY_PER_REQUEST` table | <pre>object({<br/>    max_read_request_units  = optional(number)<br/>    max_write_request_units = optional(number)<br/>  })</pre> | `null` | no |
| <a name="input_override_resource_policy_documents"></a> [override\_resource\_policy\_documents](#input\_override\_resource\_policy\_documents) | List of IAM policy documents, as JSON, that override statements of the table resource policy with the same `sid`. The placeholder `__DYNAMODB_TABLE_ARN__` is replaced with the ARN of the table or replica the policy is applied to | `list(string)` | `[]` | no |
| <a name="input_override_stream_resource_policy_documents"></a> [override\_stream\_resource\_policy\_documents](#input\_override\_stream\_resource\_policy\_documents) | List of IAM policy documents, as JSON, that override statements of the stream resource policy with the same `sid`. The placeholder `__DYNAMODB_TABLE_STREAM__` is replaced with the ARN of the stream the policy is applied to | `list(string)` | `[]` | no |
| <a name="input_point_in_time_recovery"></a> [point\_in\_time\_recovery](#input\_point\_in\_time\_recovery) | Point-in-time recovery. `{}` turns it on, with a recovery period of 35 days unless `recovery_period_in_days` (1 to 35) is set, and `{ enabled = false }` turns it off. When `null`, the setting is not managed: a new table has it off, and an existing table keeps its current setting | <pre>object({<br/>    enabled                 = optional(bool, true)<br/>    recovery_period_in_days = optional(number)<br/>  })</pre> | `null` | no |
| <a name="input_range_key"></a> [range\_key](#input\_range\_key) | Name of the sort (range) key attribute. Must be listed in `attributes` | `string` | `null` | no |
| <a name="input_read_capacity"></a> [read\_capacity](#input\_read\_capacity) | Read capacity units of the table. Required, and only sent, when `billing_mode` is `PROVISIONED`. With autoscaling, it is only the starting capacity: later changes, by autoscaling or in the configuration, are ignored | `number` | `null` | no |
| <a name="input_region"></a> [region](#input\_region) | Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration | `string` | `null` | no |
| <a name="input_replicas"></a> [replicas](#input\_replicas) | Replicas of a global table, keyed by Region name, such as `{ us-east-1 = {} }`. `consistency_mode` is `EVENTUAL` (the default) or `STRONG`; eventual consistency requires `stream_enabled` with `NEW_AND_OLD_IMAGES`. `kms_key_arn` must be a key in the replica Region. Each replica copies the table tags unless `propagate_tags = false`, and has deletion protection unless `deletion_protection_enabled = false` | <pre>map(object({<br/>    kms_key_arn                 = optional(string)<br/>    point_in_time_recovery      = optional(bool)<br/>    propagate_tags              = optional(bool, true)<br/>    deletion_protection_enabled = optional(bool, true)<br/>    consistency_mode            = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_resource_policy_statements"></a> [resource\_policy\_statements](#input\_resource\_policy\_statements) | Map of IAM policy [statements](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document#statement) for the table resource policy. The policy is applied to the table and every replica. When `resources` and `not_resources` are unset, the statement applies to the table | <pre>map(object({<br/>    sid           = optional(string)<br/>    actions       = optional(list(string))<br/>    not_actions   = optional(list(string))<br/>    effect        = optional(string, "Allow")<br/>    resources     = optional(list(string))<br/>    not_resources = optional(list(string))<br/>    principals = optional(list(object({<br/>      type        = string<br/>      identifiers = list(string)<br/>    })), [])<br/>    condition = optional(list(object({<br/>      test     = string<br/>      variable = string<br/>      values   = list(string)<br/>    })), [])<br/>  }))</pre> | `null` | no |
| <a name="input_restore_backup_arn"></a> [restore\_backup\_arn](#input\_restore\_backup\_arn) | ARN of an on-demand DynamoDB backup to restore into a new table. AWS Backup recovery point ARNs are not accepted (hashicorp/terraform-provider-aws#50490). A restored table brings back the global secondary indexes of its source, so `global_secondary_indexes` must be empty when any `restore_*` input is set | `string` | `null` | no |
| <a name="input_restore_date_time"></a> [restore\_date\_time](#input\_restore\_date\_time) | Point in time to restore, in RFC 3339 format. Used with `restore_source_name` or `restore_source_table_arn` | `string` | `null` | no |
| <a name="input_restore_source_name"></a> [restore\_source\_name](#input\_restore\_source\_name) | Name of an existing table to restore into a new table | `string` | `null` | no |
| <a name="input_restore_source_table_arn"></a> [restore\_source\_table\_arn](#input\_restore\_source\_table\_arn) | ARN of an existing table to restore into a new table. Required to restore a table from another Region | `string` | `null` | no |
| <a name="input_restore_to_latest_time"></a> [restore\_to\_latest\_time](#input\_restore\_to\_latest\_time) | Restores the source table to its latest recoverable time | `bool` | `null` | no |
| <a name="input_server_side_encryption"></a> [server\_side\_encryption](#input\_server\_side\_encryption) | Encryption at rest. When `null`, the table uses an AWS owned key. `{}` uses the AWS managed `aws/dynamodb` key, and `kms_key_arn` a customer managed key | <pre>object({<br/>    enabled     = optional(bool, true)<br/>    kms_key_arn = optional(string)<br/>  })</pre> | `null` | no |
| <a name="input_source_resource_policy_documents"></a> [source\_resource\_policy\_documents](#input\_source\_resource\_policy\_documents) | List of IAM policy documents, as JSON, merged into the table resource policy. The placeholder `__DYNAMODB_TABLE_ARN__` is replaced with the ARN of the table or replica the policy is applied to | `list(string)` | `[]` | no |
| <a name="input_source_stream_resource_policy_documents"></a> [source\_stream\_resource\_policy\_documents](#input\_source\_stream\_resource\_policy\_documents) | List of IAM policy documents, as JSON, merged into the stream resource policy. The placeholder `__DYNAMODB_TABLE_STREAM__` is replaced with the ARN of the stream the policy is applied to | `list(string)` | `[]` | no |
| <a name="input_stream_enabled"></a> [stream\_enabled](#input\_stream\_enabled) | Whether DynamoDB Streams is on. Replicas with eventual consistency require it, with `stream_view_type = "NEW_AND_OLD_IMAGES"` | `bool` | `false` | no |
| <a name="input_stream_resource_policy_statements"></a> [stream\_resource\_policy\_statements](#input\_stream\_resource\_policy\_statements) | Map of IAM policy [statements](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document#statement) for the stream resource policy. The policy is applied to the stream of the table and of every replica, so `stream_enabled` must be `true`. When `resources` and `not_resources` are unset, the statement applies to the stream | <pre>map(object({<br/>    sid           = optional(string)<br/>    actions       = optional(list(string))<br/>    not_actions   = optional(list(string))<br/>    effect        = optional(string, "Allow")<br/>    resources     = optional(list(string))<br/>    not_resources = optional(list(string))<br/>    principals = optional(list(object({<br/>      type        = string<br/>      identifiers = list(string)<br/>    })), [])<br/>    condition = optional(list(object({<br/>      test     = string<br/>      variable = string<br/>      values   = list(string)<br/>    })), [])<br/>  }))</pre> | `null` | no |
| <a name="input_stream_view_type"></a> [stream\_view\_type](#input\_stream\_view\_type) | What the stream records for a changed item: `KEYS_ONLY`, `NEW_IMAGE`, `OLD_IMAGE` or `NEW_AND_OLD_IMAGES` | `string` | `null` | no |
| <a name="input_table_class"></a> [table\_class](#input\_table\_class) | Table class: `STANDARD` or `STANDARD_INFREQUENT_ACCESS`. DynamoDB uses `STANDARD` when unset | `string` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to add to all resources, including the autoscaling targets. Replicas copy them when their `propagate_tags` is `true` | `map(string)` | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Create, update and delete timeouts of the table. Set to `null` to use the provider defaults | <pre>object({<br/>    create = optional(string)<br/>    update = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | <pre>{<br/>  "create": "10m",<br/>  "delete": "10m",<br/>  "update": "60m"<br/>}</pre> | no |
| <a name="input_ttl"></a> [ttl](#input\_ttl) | Time to Live. `attribute_name` is the attribute holding the expiry time, in Unix epoch seconds. To turn TTL off, set `enabled = false` and keep the same `attribute_name`. AWS allows one TTL change per table about every hour | <pre>object({<br/>    enabled        = optional(bool, true)<br/>    attribute_name = string<br/>  })</pre> | `null` | no |
| <a name="input_warm_throughput"></a> [warm\_throughput](#input\_warm\_throughput) | Warm throughput of the table, in read and write units per second, at least 12000 and 4000. AWS does not allow lowering either value once it is raised. The default values (12000 read and 4000 write) show a diff on every plan, so use higher values or leave it unset | <pre>object({<br/>    read_units_per_second  = optional(number)<br/>    write_units_per_second = optional(number)<br/>  })</pre> | `null` | no |
| <a name="input_write_capacity"></a> [write\_capacity](#input\_write\_capacity) | Write capacity units of the table. Required, and only sent, when `billing_mode` is `PROVISIONED`. With autoscaling, it is only the starting capacity: later changes, by autoscaling or in the configuration, are ignored | `number` | `null` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_dynamodb_table_arn"></a> [dynamodb\_table\_arn](#output\_dynamodb\_table\_arn) | ARN of the table |
| <a name="output_dynamodb_table_global_secondary_indexes"></a> [dynamodb\_table\_global\_secondary\_indexes](#output\_dynamodb\_table\_global\_secondary\_indexes) | Global secondary indexes by key, each with its `arn` and `name` |
| <a name="output_dynamodb_table_id"></a> [dynamodb\_table\_id](#output\_dynamodb\_table\_id) | ID of the table, which is its name |
| <a name="output_dynamodb_table_name"></a> [dynamodb\_table\_name](#output\_dynamodb\_table\_name) | Name of the table |
| <a name="output_dynamodb_table_replica_arns"></a> [dynamodb\_table\_replica\_arns](#output\_dynamodb\_table\_replica\_arns) | ARNs of the replicas by Region |
| <a name="output_dynamodb_table_replica_stream_arns"></a> [dynamodb\_table\_replica\_stream\_arns](#output\_dynamodb\_table\_replica\_stream\_arns) | ARNs of the replica streams by Region |
| <a name="output_dynamodb_table_replica_stream_labels"></a> [dynamodb\_table\_replica\_stream\_labels](#output\_dynamodb\_table\_replica\_stream\_labels) | Timestamps, in ISO 8601 format, of the replica streams by Region |
| <a name="output_dynamodb_table_replicas"></a> [dynamodb\_table\_replicas](#output\_dynamodb\_table\_replicas) | Replicas by Region, with all their attributes |
| <a name="output_dynamodb_table_resource_policy_revision_id"></a> [dynamodb\_table\_resource\_policy\_revision\_id](#output\_dynamodb\_table\_resource\_policy\_revision\_id) | Revision ID of the table resource policy |
| <a name="output_dynamodb_table_stream_arn"></a> [dynamodb\_table\_stream\_arn](#output\_dynamodb\_table\_stream\_arn) | ARN of the table stream, when `stream_enabled` is `true` |
| <a name="output_dynamodb_table_stream_label"></a> [dynamodb\_table\_stream\_label](#output\_dynamodb\_table\_stream\_label) | Timestamp, in ISO 8601 format, of the table stream |
<!-- END_TF_DOCS -->

## Authors

Module is maintained by [Anton Babenko](https://github.com/antonbabenko) with help from [these awesome contributors](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/graphs/contributors).

## License

Apache 2 Licensed. See [LICENSE](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/tree/master/LICENSE) for full details.
