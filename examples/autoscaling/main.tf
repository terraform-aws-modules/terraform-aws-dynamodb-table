provider "aws" {
  region = "eu-west-1"
}

resource "random_pet" "this" {
  length = 2
}

# Replicas of a PROVISIONED table need the table and every index autoscaled. They are not
# created together with the table: apply with `replica_regions = []` first, then add the Regions
module "dynamodb_table" {
  source = "../../"

  name                        = "my-table-${random_pet.this.id}"
  hash_key                    = "id"
  range_key                   = "title"
  billing_mode                = "PROVISIONED"
  read_capacity               = 5
  write_capacity              = 5
  deletion_protection_enabled = false

  stream_enabled   = true
  stream_view_type = "NEW_AND_OLD_IMAGES"

  replicas = { for region in var.replica_regions : region => { deletion_protection_enabled = false } }

  autoscaling = {
    enabled = true

    defaults = {
      scale_in_cooldown  = 60
      scale_out_cooldown = 60
      target_value       = 70
    }

    read = {
      scale_in_cooldown  = 50
      scale_out_cooldown = 40
      target_value       = 45
      max_capacity       = 10
    }

    write = { min_capacity = 5, max_capacity = 10 }
  }

  attributes = {
    id    = "N"
    title = "S"
    age   = "N"
  }

  global_secondary_indexes = {
    # Autoscaled with the table
    TitleIndex = {
      hash_keys          = ["title"]
      range_keys         = ["age"]
      projection_type    = "INCLUDE"
      non_key_attributes = ["id"]
      read_capacity      = 10
      write_capacity     = 10

      autoscaling = {
        read = {
          min_capacity       = 10
          max_capacity       = 30
          scale_in_cooldown  = 30
          scale_out_cooldown = 30
          target_value       = 60
        }

        write = {
          min_capacity       = 10
          max_capacity       = 30
          scale_in_cooldown  = 30
          scale_out_cooldown = 30
          target_value       = 60
        }
      }
    }

    # Replicas of a PROVISIONED table need every index autoscaled
    AgeIndex = {
      hash_keys       = ["age"]
      projection_type = "KEYS_ONLY"
      read_capacity   = 1
      write_capacity  = 1

      autoscaling = {
        read  = { max_capacity = 10 }
        write = { max_capacity = 10 }
      }
    }
  }

  tags = {
    Terraform   = "true"
    Environment = "staging"
  }
}

# Fixed capacity on the table and on its index, with no autoscaling and no replicas
module "provisioned_dynamodb_table" {
  source = "../../"

  name                        = "provisioned-${random_pet.this.id}"
  hash_key                    = "id"
  billing_mode                = "PROVISIONED"
  read_capacity               = 7
  write_capacity              = 3
  table_class                 = "STANDARD_INFREQUENT_ACCESS"
  deletion_protection_enabled = false

  attributes = {
    id    = "N"
    title = "S"
  }

  global_secondary_indexes = {
    TitleIndex = {
      hash_keys       = ["title"]
      projection_type = "ALL"
      read_capacity   = 4
      write_capacity  = 6
    }
  }

  tags = {
    Terraform   = "true"
    Environment = "staging"
  }
}

# An autoscaled table whose index keeps fixed capacity: without an `autoscaling` block the index
# is not autoscaled. DynamoDB rejects such an index in a global table, so there are no replicas
module "autoscaled_fixed_index_dynamodb_table" {
  source = "../../"

  name                        = "fixed-index-${random_pet.this.id}"
  hash_key                    = "id"
  range_key                   = "created"
  billing_mode                = "PROVISIONED"
  read_capacity               = 8
  write_capacity              = 9
  deletion_protection_enabled = false

  ttl = {
    attribute_name = "expires_at"
  }

  point_in_time_recovery = {
    recovery_period_in_days = 14
  }

  # Encrypted with the AWS managed `aws/dynamodb` key
  server_side_encryption = {}

  local_secondary_indexes = {
    ScoreIndex = {
      range_key       = "score"
      projection_type = "KEYS_ONLY"
    }
  }

  autoscaling = {
    enabled = true

    read = {
      min_capacity = 6
      max_capacity = 20
      target_value = 55
    }

    write = { min_capacity = 7, max_capacity = 18 }
  }

  attributes = {
    id      = "N"
    created = "N"
    score   = "N"
    title   = "S"
  }

  global_secondary_indexes = {
    TitleIndex = {
      hash_keys       = ["title"]
      projection_type = "KEYS_ONLY"
      read_capacity   = 4
      write_capacity  = 6
    }

    # Only the read capacity of this index is autoscaled. Its write capacity is not scaled, and
    # like every capacity of an autoscaled index, later edits to it are ignored
    CreatedIndex = {
      hash_keys       = ["created"]
      projection_type = "KEYS_ONLY"
      read_capacity   = 3
      write_capacity  = 2

      autoscaling = {
        read = { max_capacity = 12 }
      }
    }
  }

  tags = {
    Terraform   = "true"
    Environment = "staging"
  }
}

# Every input set, none of it applied: a disabled module creates nothing
module "disabled_dynamodb_table" {
  source = "../../"

  create = false

  name                        = "disabled-${random_pet.this.id}"
  hash_key                    = "id"
  billing_mode                = "PROVISIONED"
  read_capacity               = 5
  write_capacity              = 5
  table_class                 = "STANDARD_INFREQUENT_ACCESS"
  deletion_protection_enabled = false
  stream_enabled              = true
  stream_view_type            = "NEW_AND_OLD_IMAGES"

  replicas = { us-east-1 = { deletion_protection_enabled = false } }

  autoscaling = {
    enabled = true
    read    = { max_capacity = 10 }
    write   = { max_capacity = 10 }
  }

  attributes = {
    id    = "N"
    title = "S"
  }

  global_secondary_indexes = {
    TitleIndex = {
      hash_keys       = ["title"]
      projection_type = "ALL"
      read_capacity   = 5
      write_capacity  = 5
      autoscaling     = { read = { max_capacity = 10 }, write = { max_capacity = 10 } }
    }
  }

  tags = {
    Terraform = "true"
  }
}
