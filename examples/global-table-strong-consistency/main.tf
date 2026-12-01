provider "aws" {
  region = "us-east-1"
}

resource "random_pet" "this" {
  length = 2
}

# Multi-Region Strong Consistency: one STRONG replica and a witness, exactly three Regions in
# total, all from the MRSC Region list
module "dynamodb_table" {
  source = "../../"

  name                        = "my-table-${random_pet.this.id}"
  hash_key                    = "id"
  deletion_protection_enabled = false

  attributes = {
    id = "S"
  }

  replicas = {
    us-east-2 = {
      consistency_mode            = "STRONG"
      deletion_protection_enabled = false
    }
  }

  global_table_witness = {
    region_name = "us-west-2"
  }

  tags = {
    Terraform   = "true"
    Environment = "staging"
  }
}
