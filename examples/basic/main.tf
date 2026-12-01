provider "aws" {
  region = "eu-west-1"
}

locals {
  name = "my-table-${random_pet.this.id}"
  tags = {
    Terraform   = "true"
    Environment = "staging"
  }
  # The account root, taken from a key ARN, a principal that always exists, as resource policies reject principals that do not
  account_root = "arn:aws:iam::${split(":", aws_kms_key.this.arn)[4]}:root"

  # The placeholders are replaced with the ARN of the table (or stream) the policy is applied to
  table_source_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DescribeTable"
      Effect    = "Allow"
      Principal = { AWS = local.account_root }
      Action    = "dynamodb:DescribeTable"
      Resource  = "__DYNAMODB_TABLE_ARN__"
    }]
  })

  table_override_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "ReadItems"
      Effect    = "Allow"
      Principal = { AWS = local.account_root }
      Action    = "dynamodb:GetItem"
      Resource  = "__DYNAMODB_TABLE_ARN__"
    }]
  })

  stream_source_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DescribeStream"
      Effect    = "Allow"
      Principal = { AWS = local.account_root }
      Action    = "dynamodb:DescribeStream"
      Resource  = "__DYNAMODB_TABLE_STREAM__"
    }]
  })

  stream_override_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "ReadStream"
      Effect    = "Allow"
      Principal = { AWS = local.account_root }
      Action    = ["dynamodb:DescribeStream", "dynamodb:GetRecords"]
      Resource  = "__DYNAMODB_TABLE_STREAM__"
    }]
  })
}

################################################################################
# Supporting Resources
################################################################################

resource "random_pet" "this" {
  length = 2
}

resource "aws_kms_key" "this" {
  description = "CMK for ${local.name}"
  tags        = local.tags
}

resource "aws_kinesis_stream" "this" {
  name        = local.name
  shard_count = 1
  tags        = local.tags
}

################################################################################
# DynamoDB Table
################################################################################

module "dynamodb_table" {
  source = "../../"

  region = "eu-west-1"

  name                        = local.name
  hash_key                    = "id"
  range_key                   = "title"
  billing_mode                = "PAY_PER_REQUEST"
  table_class                 = "STANDARD"
  deletion_protection_enabled = false

  attributes = {
    id       = "N"
    title    = "S"
    age      = "N"
    category = "S"
  }

  # Raising warm throughput above the default is a one-time charge. On the table, the default pair
  # (12000 and 4000) is not read back from the service, so it shows as a diff on every plan
  warm_throughput = {
    read_units_per_second  = 12100
    write_units_per_second = 4100
  }

  on_demand_throughput = {
    max_read_request_units  = 1
    max_write_request_units = 1
  }

  stream_enabled   = true
  stream_view_type = "NEW_AND_OLD_IMAGES"

  server_side_encryption = {
    kms_key_arn = aws_kms_key.this.arn
  }

  point_in_time_recovery = {
    recovery_period_in_days = 7
  }

  ttl = {
    attribute_name = "expires_at"
  }

  timeouts = {
    create = "30m"
    update = "60m"
    delete = "30m"
  }

  local_secondary_indexes = {
    AgeIndex = {
      range_key       = "age"
      projection_type = "ALL"
    }
  }

  global_secondary_indexes = {
    # Key types come from `attributes`
    TitleIndex = {
      hash_keys          = ["title"]
      range_keys         = ["age"]
      projection_type    = "INCLUDE"
      non_key_attributes = ["id"]

      on_demand_throughput = {
        max_read_request_units  = 1
        max_write_request_units = 1
      }

      warm_throughput = {
        read_units_per_second  = 12000
        write_units_per_second = 4000
      }

      contributor_insights = {
        mode = "ACCESSED_AND_THROTTLED_KEYS"
      }

      timeouts = {
        create = "30m"
        update = "60m"
        delete = "30m"
      }
    }

    # Two hash keys form a multi-attribute partition key
    CategoryIndex = {
      name            = "category-${local.name}"
      hash_keys       = ["category", "title"]
      projection_type = "KEYS_ONLY"
    }
  }

  contributor_insights = {
    mode = "THROTTLED_KEYS"
  }

  kinesis_streaming_destinations = {
    main = {
      stream_arn                               = aws_kinesis_stream.this.arn
      approximate_creation_date_time_precision = "MICROSECOND"
    }
  }

  resource_policy_statements = {
    ReadItems = {
      actions    = ["dynamodb:GetItem", "dynamodb:Query"]
      principals = [{ type = "AWS", identifiers = [local.account_root] }]
    }

    DenyInsecureTransport = {
      effect     = "Deny"
      actions    = ["dynamodb:GetItem"]
      principals = [{ type = "AWS", identifiers = ["*"] }]
      condition  = [{ test = "Bool", variable = "aws:SecureTransport", values = ["false"] }]
    }
  }

  source_resource_policy_documents = [local.table_source_policy]

  override_resource_policy_documents = [local.table_override_policy]

  stream_resource_policy_statements = {
    ReadStream = {
      actions    = ["dynamodb:DescribeStream", "dynamodb:GetRecords", "dynamodb:GetShardIterator"]
      principals = [{ type = "AWS", identifiers = [local.account_root] }]
    }
  }

  source_stream_resource_policy_documents = [local.stream_source_policy]

  override_stream_resource_policy_documents = [local.stream_override_policy]

  tags = local.tags
}

module "disabled_dynamodb_table" {
  source = "../../"

  create = false
}
