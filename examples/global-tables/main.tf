provider "aws" {
  region = "eu-west-1"
}

locals {
  tags = {
    Terraform   = "true"
    Environment = "staging"
  }

  # The account root, taken from a key ARN, a principal that always exists, as resource policies reject principals that do not
  account_root = "arn:aws:iam::${split(":", aws_kms_key.primary.arn)[4]}:root"
}

################################################################################
# Supporting Resources
################################################################################

resource "random_pet" "this" {
  length = 2
}

resource "aws_kms_key" "primary" {
  region = "eu-west-1"

  description = "CMK for primary region"
  tags        = local.tags
}

resource "aws_kms_key" "secondary" {
  region = "us-east-1"

  description = "CMK for secondary region"
  tags        = local.tags
}

################################################################################
# DynamoDB Global Table
################################################################################

module "dynamodb_table" {
  source = "../../"

  name             = "my-table-${random_pet.this.id}"
  hash_key         = "id"
  range_key        = "title"
  stream_enabled   = true
  stream_view_type = "NEW_AND_OLD_IMAGES"

  deletion_protection_enabled = false
  server_side_encryption      = { kms_key_arn = aws_kms_key.primary.arn }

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
      kms_key_arn                 = aws_kms_key.secondary.arn
      propagate_tags              = true
      point_in_time_recovery      = true
      deletion_protection_enabled = false
    }
  }

  # Applied to the table and to its replica
  resource_policy_statements = {
    ReadItems = {
      actions    = ["dynamodb:GetItem", "dynamodb:Query"]
      principals = [{ type = "AWS", identifiers = [local.account_root] }]
    }
  }

  # Applied to the stream of the table and of its replica
  stream_resource_policy_statements = {
    ReadStream = {
      actions    = ["dynamodb:DescribeStream", "dynamodb:GetRecords", "dynamodb:GetShardIterator"]
      principals = [{ type = "AWS", identifiers = [local.account_root] }]
    }
  }

  tags = local.tags
}
