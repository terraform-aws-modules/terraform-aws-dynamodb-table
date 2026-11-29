variable "create" {
  description = "Whether to create the table and its resources. When `false`, the module creates nothing and its outputs are null or empty"
  type        = bool
  default     = true
}

variable "region" {
  description = "Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration"
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to add to all resources, including the autoscaling targets. Replicas copy them when their `propagate_tags` is `true`"
  type        = map(string)
  default     = {}
}

################################################################################
# Table
################################################################################

variable "name" {
  description = "Name of the table"
  type        = string
  default     = null
}

variable "hash_key" {
  description = "Name of the partition (hash) key attribute. Must be listed in `attributes`"
  type        = string
  default     = null
}

variable "range_key" {
  description = "Name of the sort (range) key attribute. Must be listed in `attributes`"
  type        = string
  default     = null
}

variable "attributes" {
  description = "Key attributes, as a map of attribute name to type: `S` (string), `N` (number) or `B` (binary). List the table keys, the local secondary index sort keys and every global secondary index key. List key attributes only: DynamoDB takes no schema for the other attributes of an item"
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for t in values(var.attributes) : contains(["S", "N", "B"], t)])
    error_message = "Attribute types must be S, N or B."
  }
}

variable "billing_mode" {
  description = "Billing mode of the table: `PAY_PER_REQUEST` (on-demand) or `PROVISIONED`"
  type        = string
  default     = "PAY_PER_REQUEST"

  validation {
    condition     = contains(["PROVISIONED", "PAY_PER_REQUEST"], var.billing_mode)
    error_message = "billing_mode must be PROVISIONED or PAY_PER_REQUEST."
  }
}

variable "read_capacity" {
  description = "Read capacity units of the table. Required, and only sent, when `billing_mode` is `PROVISIONED`. With autoscaling, it is only the starting capacity: later changes, by autoscaling or in the configuration, are ignored"
  type        = number
  default     = null
}

variable "write_capacity" {
  description = "Write capacity units of the table. Required, and only sent, when `billing_mode` is `PROVISIONED`. With autoscaling, it is only the starting capacity: later changes, by autoscaling or in the configuration, are ignored"
  type        = number
  default     = null
}

variable "on_demand_throughput" {
  description = "Maximum read and write request units per second of a `PAY_PER_REQUEST` table"
  type = object({
    max_read_request_units  = optional(number)
    max_write_request_units = optional(number)
  })
  default = null
}

variable "warm_throughput" {
  description = "Warm throughput of the table, in read and write units per second, at least 12000 and 4000. AWS does not allow lowering either value once it is raised. The default values (12000 read and 4000 write) show a diff on every plan, so use higher values or leave it unset"
  type = object({
    read_units_per_second  = optional(number)
    write_units_per_second = optional(number)
  })
  default = null
}

variable "table_class" {
  description = "Table class: `STANDARD` or `STANDARD_INFREQUENT_ACCESS`. DynamoDB uses `STANDARD` when unset"
  type        = string
  default     = null

  validation {
    condition     = var.table_class == null ? true : contains(["STANDARD", "STANDARD_INFREQUENT_ACCESS"], var.table_class)
    error_message = "table_class must be STANDARD or STANDARD_INFREQUENT_ACCESS."
  }
}

variable "deletion_protection_enabled" {
  description = "Whether deletion protection is on. Set it to `false` and apply before destroying the table"
  type        = bool
  default     = true
}

variable "stream_enabled" {
  description = "Whether DynamoDB Streams is on. Replicas with eventual consistency require it, with `stream_view_type = \"NEW_AND_OLD_IMAGES\"`"
  type        = bool
  default     = false
}

variable "stream_view_type" {
  description = "What the stream records for a changed item: `KEYS_ONLY`, `NEW_IMAGE`, `OLD_IMAGE` or `NEW_AND_OLD_IMAGES`"
  type        = string
  default     = null
}

variable "server_side_encryption" {
  description = "Encryption at rest. When `null`, the table uses an AWS owned key. `{}` uses the AWS managed `aws/dynamodb` key, and `kms_key_arn` a customer managed key"
  type = object({
    enabled     = optional(bool, true)
    kms_key_arn = optional(string)
  })
  default = null
}

variable "point_in_time_recovery" {
  description = "Point-in-time recovery. `{}` turns it on, with a recovery period of 35 days unless `recovery_period_in_days` (1 to 35) is set, and `{ enabled = false }` turns it off. When `null`, the setting is not managed: a new table has it off, and an existing table keeps its current setting"
  type = object({
    enabled                 = optional(bool, true)
    recovery_period_in_days = optional(number)
  })
  default = null
}

variable "ttl" {
  description = "Time to Live. `attribute_name` is the attribute holding the expiry time, in Unix epoch seconds. To turn TTL off, set `enabled = false` and keep the same `attribute_name`. AWS allows one TTL change per table about every hour"
  type = object({
    enabled        = optional(bool, true)
    attribute_name = string
  })
  default = null
}

variable "local_secondary_indexes" {
  description = "Local secondary indexes, keyed by index name unless `name` is set. Each uses the partition key of the table and its own `range_key`, which must be listed in `attributes`. They can only be created with the table"
  type = map(object({
    name               = optional(string)
    range_key          = string
    projection_type    = string
    non_key_attributes = optional(list(string))
  }))
  default  = {}
  nullable = false
}

variable "global_secondary_indexes" {
  description = "Global secondary indexes, keyed by index name unless `name` is set, each a standalone `aws_dynamodb_global_secondary_index`. `hash_keys` (1 to 4) and `range_keys` (0 to 4) name the key attributes in order; each must be listed in `attributes`. They are lists, unlike the table's `hash_key` and `range_key`, because an index key can span several attributes. `read_capacity` and `write_capacity` are required when `billing_mode` is `PROVISIONED`. An `autoscaling` object autoscales the index when the top-level `autoscaling.enabled` is `true`, with the same `read` and `write` shape as the table; each creates a target whose minimum capacity defaults to the index capacity, and cooldowns and target default to `autoscaling.defaults`. `contributor_insights` applies to the main Region only"
  type = map(object({
    name               = optional(string)
    hash_keys          = list(string)
    range_keys         = optional(list(string), [])
    projection_type    = string
    non_key_attributes = optional(list(string))
    read_capacity      = optional(number)
    write_capacity     = optional(number)
    on_demand_throughput = optional(object({
      max_read_request_units  = optional(number)
      max_write_request_units = optional(number)
    }))
    warm_throughput = optional(object({
      read_units_per_second  = number
      write_units_per_second = number
    }))
    contributor_insights = optional(object({
      mode = optional(string)
    }))
    autoscaling = optional(object({
      enabled = optional(bool, true)
      read = optional(object({
        max_capacity       = number
        min_capacity       = optional(number)
        scale_in_cooldown  = optional(number)
        scale_out_cooldown = optional(number)
        target_value       = optional(number)
      }))
      write = optional(object({
        max_capacity       = number
        min_capacity       = optional(number)
        scale_in_cooldown  = optional(number)
        scale_out_cooldown = optional(number)
        target_value       = optional(number)
      }))
    }))
    timeouts = optional(object({
      create = optional(string)
      update = optional(string)
      delete = optional(string)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for v in var.global_secondary_indexes : length(v.hash_keys) >= 1 && length(v.hash_keys) <= 4 && length(v.range_keys) <= 4])
    error_message = "Each global secondary index needs 1 to 4 hash_keys and at most 4 range_keys."
  }
}

variable "replicas" {
  description = "Replicas of a global table, keyed by Region name, such as `{ us-east-1 = {} }`. `consistency_mode` is `EVENTUAL` (the default) or `STRONG`; eventual consistency requires `stream_enabled` with `NEW_AND_OLD_IMAGES`. `kms_key_arn` must be a key in the replica Region. Each replica copies the table tags unless `propagate_tags = false`, and has deletion protection unless `deletion_protection_enabled = false`"
  type = map(object({
    kms_key_arn                 = optional(string)
    point_in_time_recovery      = optional(bool)
    propagate_tags              = optional(bool, true)
    deletion_protection_enabled = optional(bool, true)
    consistency_mode            = optional(string)
  }))
  default  = {}
  nullable = false
}

variable "global_table_witness" {
  description = "Witness Region of a Multi-Region Strong Consistency global table. Requires exactly one replica with `consistency_mode = \"STRONG\"`"
  type = object({
    region_name = string
  })
  default = null
}

variable "import_table" {
  description = "Imports data from S3 when the table is created. `input_format` is `CSV`, `DYNAMODB_JSON` or `ION`, and `input_compression_type` is `GZIP`, `ZSTD` or `NONE`. Changing `s3_bucket_source` replaces the table; the other settings have no effect on an existing table"
  type = object({
    input_format           = string
    input_compression_type = optional(string)
    input_format_options = optional(object({
      csv = optional(object({
        delimiter   = optional(string)
        header_list = optional(list(string))
      }))
    }))
    s3_bucket_source = object({
      bucket       = string
      bucket_owner = optional(string)
      key_prefix   = optional(string)
    })
  })
  default = null
}

variable "restore_backup_arn" {
  description = "ARN of an on-demand DynamoDB backup to restore into a new table. AWS Backup recovery point ARNs are not accepted (hashicorp/terraform-provider-aws#50490). A restored table brings back the global secondary indexes of its source, so `global_secondary_indexes` must be empty when any `restore_*` input is set"
  type        = string
  default     = null
}

variable "restore_date_time" {
  description = "Point in time to restore, in RFC 3339 format. Used with `restore_source_name` or `restore_source_table_arn`"
  type        = string
  default     = null
}

variable "restore_source_name" {
  description = "Name of an existing table to restore into a new table"
  type        = string
  default     = null
}

variable "restore_source_table_arn" {
  description = "ARN of an existing table to restore into a new table. Required to restore a table from another Region"
  type        = string
  default     = null
}

variable "restore_to_latest_time" {
  description = "Restores the source table to its latest recoverable time"
  type        = bool
  default     = null
}

variable "timeouts" {
  description = "Create, update and delete timeouts of the table. Set to `null` to use the provider defaults"
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = {
    create = "10m"
    update = "60m"
    delete = "10m"
  }
}

################################################################################
# Contributor Insights and Kinesis Streaming
################################################################################

variable "contributor_insights" {
  description = "Turns on CloudWatch Contributor Insights for the table. `mode` is `ACCESSED_AND_THROTTLED_KEYS` or `THROTTLED_KEYS`. Applies to the main Region only"
  type = object({
    mode = optional(string)
  })
  default = null
}

variable "kinesis_streaming_destinations" {
  description = "Kinesis data streams that receive item-level changes from the table, keyed by any name. `approximate_creation_date_time_precision` is `MILLISECOND` or `MICROSECOND`. Applies to the main Region only"
  type = map(object({
    stream_arn                               = string
    approximate_creation_date_time_precision = optional(string)
  }))
  default  = {}
  nullable = false
}

################################################################################
# Resource Policy
################################################################################

variable "resource_policy_statements" {
  description = "Map of IAM policy [statements](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document#statement) for the table resource policy. The policy is applied to the table and every replica. When `resources` and `not_resources` are unset, the statement applies to the table"
  type = map(object({
    sid           = optional(string)
    actions       = optional(list(string))
    not_actions   = optional(list(string))
    effect        = optional(string, "Allow")
    resources     = optional(list(string))
    not_resources = optional(list(string))
    principals = optional(list(object({
      type        = string
      identifiers = list(string)
    })), [])
    condition = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default = null
}

variable "source_resource_policy_documents" {
  description = "List of IAM policy documents, as JSON, merged into the table resource policy. The placeholder `__DYNAMODB_TABLE_ARN__` is replaced with the ARN of the table or replica the policy is applied to"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "override_resource_policy_documents" {
  description = "List of IAM policy documents, as JSON, that override statements of the table resource policy with the same `sid`. The placeholder `__DYNAMODB_TABLE_ARN__` is replaced with the ARN of the table or replica the policy is applied to"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "stream_resource_policy_statements" {
  description = "Map of IAM policy [statements](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document#statement) for the stream resource policy. The policy is applied to the stream of the table and of every replica, so `stream_enabled` must be `true`. When `resources` and `not_resources` are unset, the statement applies to the stream"
  type = map(object({
    sid           = optional(string)
    actions       = optional(list(string))
    not_actions   = optional(list(string))
    effect        = optional(string, "Allow")
    resources     = optional(list(string))
    not_resources = optional(list(string))
    principals = optional(list(object({
      type        = string
      identifiers = list(string)
    })), [])
    condition = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default = null
}

variable "source_stream_resource_policy_documents" {
  description = "List of IAM policy documents, as JSON, merged into the stream resource policy. The placeholder `__DYNAMODB_TABLE_STREAM__` is replaced with the ARN of the stream the policy is applied to"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "override_stream_resource_policy_documents" {
  description = "List of IAM policy documents, as JSON, that override statements of the stream resource policy with the same `sid`. The placeholder `__DYNAMODB_TABLE_STREAM__` is replaced with the ARN of the stream the policy is applied to"
  type        = list(string)
  default     = []
  nullable    = false
}

################################################################################
# Autoscaling
################################################################################

variable "autoscaling" {
  description = "Application Auto Scaling of a `PROVISIONED` table. `read` and `write` each create an autoscaling target for that capacity of the table; leave one out to keep it fixed. `min_capacity` defaults to `read_capacity` or `write_capacity`. `defaults` fills the unset cooldowns (seconds) and target utilization (percent) of the table and its indexes. Each index opts in with its own `autoscaling` object. Managed in the main Region; DynamoDB copies the settings to replicas"
  type = object({
    enabled = optional(bool, false)
    defaults = optional(object({
      scale_in_cooldown  = optional(number, 0)
      scale_out_cooldown = optional(number, 0)
      target_value       = optional(number, 70)
    }), {})
    read = optional(object({
      max_capacity       = number
      min_capacity       = optional(number)
      scale_in_cooldown  = optional(number)
      scale_out_cooldown = optional(number)
      target_value       = optional(number)
    }))
    write = optional(object({
      max_capacity       = number
      min_capacity       = optional(number)
      scale_in_cooldown  = optional(number)
      scale_out_cooldown = optional(number)
      target_value       = optional(number)
    }))
  })
  default  = {}
  nullable = false
}
