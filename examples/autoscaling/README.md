# Provisioned table with autoscaling example

Creates provisioned tables in `eu-west-1`:

- `dynamodb_table`: autoscaling on the table and on two global secondary indexes, with a stream, and optional replicas
- `provisioned_dynamodb_table`: fixed capacity on the table and on its index, with no autoscaling, in the `STANDARD_INFREQUENT_ACCESS` table class
- `autoscaled_fixed_index_dynamodb_table`: an autoscaled table with one index at fixed capacity and one that autoscales its read capacity only, with a local secondary index, Time to Live, point-in-time recovery and the AWS managed key
- `disabled_dynamodb_table`: every input set with `create = false`, which creates nothing

Read [Resource addresses](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/blob/master/README.md#resource-addresses) before turning autoscaling on or off for an existing table.

## Usage

To run this example:

```bash
terraform init
terraform plan
terraform apply
```

Replicas of a provisioned table with autoscaling cannot be created in the same apply as the table (hashicorp/terraform-provider-aws#13097). Add them in a second apply:

```bash
terraform apply -var 'replica_regions=["us-east-1"]'
```

After `terraform destroy`, deregister the autoscaling targets that DynamoDB left in each replica Region, as shown in [Global tables](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/blob/master/README.md#global-tables).

These examples create resources that cost money. Run `terraform destroy` when you no longer need them. Deletion protection is off in every example so that the destroy works.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.5.7 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.58 |
| <a name="requirement_random"></a> [random](#requirement\_random) | >= 2.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_random"></a> [random](#provider\_random) | >= 2.0 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_autoscaled_fixed_index_dynamodb_table"></a> [autoscaled\_fixed\_index\_dynamodb\_table](#module\_autoscaled\_fixed\_index\_dynamodb\_table) | ../../ | n/a |
| <a name="module_disabled_dynamodb_table"></a> [disabled\_dynamodb\_table](#module\_disabled\_dynamodb\_table) | ../../ | n/a |
| <a name="module_dynamodb_table"></a> [dynamodb\_table](#module\_dynamodb\_table) | ../../ | n/a |
| <a name="module_provisioned_dynamodb_table"></a> [provisioned\_dynamodb\_table](#module\_provisioned\_dynamodb\_table) | ../../ | n/a |

## Resources

| Name | Type |
|------|------|
| [random_pet.this](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/pet) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_replica_regions"></a> [replica\_regions](#input\_replica\_regions) | Regions to replicate the table to. Leave empty for the first apply, then add the Regions in a second apply | `list(string)` | `[]` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_dynamodb_table_arn"></a> [dynamodb\_table\_arn](#output\_dynamodb\_table\_arn) | ARN of the DynamoDB table |
| <a name="output_dynamodb_table_id"></a> [dynamodb\_table\_id](#output\_dynamodb\_table\_id) | ID of the DynamoDB table |
| <a name="output_dynamodb_table_replica_arns"></a> [dynamodb\_table\_replica\_arns](#output\_dynamodb\_table\_replica\_arns) | Map of the Table replicas ARNs |
| <a name="output_dynamodb_table_replica_stream_arns"></a> [dynamodb\_table\_replica\_stream\_arns](#output\_dynamodb\_table\_replica\_stream\_arns) | Map of the Table replicas stream ARNs |
| <a name="output_dynamodb_table_replica_stream_labels"></a> [dynamodb\_table\_replica\_stream\_labels](#output\_dynamodb\_table\_replica\_stream\_labels) | Map of the timestamps of the Table replicas stream |
| <a name="output_dynamodb_table_replicas"></a> [dynamodb\_table\_replicas](#output\_dynamodb\_table\_replicas) | Map of Table replicas by region |
| <a name="output_dynamodb_table_stream_arn"></a> [dynamodb\_table\_stream\_arn](#output\_dynamodb\_table\_stream\_arn) | The ARN of the Table Stream |
| <a name="output_dynamodb_table_stream_label"></a> [dynamodb\_table\_stream\_label](#output\_dynamodb\_table\_stream\_label) | A timestamp, in ISO 8601 format of the Table Stream |
<!-- END_TF_DOCS -->
