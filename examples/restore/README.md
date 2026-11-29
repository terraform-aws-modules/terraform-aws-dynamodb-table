# Restore example

Creates a source table with point-in-time recovery in `eu-west-1` and restores it into new tables:

- `restored_by_name`: the latest recoverable time, by source table name
- `restored_by_arn`: by source table ARN, at `restore_date_time` when set, otherwise the latest recoverable time
- `restored_from_backup`: an on-demand backup, only when `backup_arn` is set

A restored table brings back the indexes of its source, so `global_secondary_indexes` is not set. See [Restoring a table](https://github.com/terraform-aws-modules/terraform-aws-dynamodb-table/blob/master/README.md#restoring-a-table).

## Usage

To run this example:

```bash
terraform init
terraform plan
terraform apply
```

To restore to a point in time, or from an on-demand backup:

```bash
terraform apply -var 'restore_date_time=2026-01-01T00:00:00Z'
terraform apply -var 'backup_arn=<ARN of an on-demand backup>'
```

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
| <a name="module_restored_by_arn"></a> [restored\_by\_arn](#module\_restored\_by\_arn) | ../../ | n/a |
| <a name="module_restored_by_name"></a> [restored\_by\_name](#module\_restored\_by\_name) | ../../ | n/a |
| <a name="module_restored_from_backup"></a> [restored\_from\_backup](#module\_restored\_from\_backup) | ../../ | n/a |
| <a name="module_source_table"></a> [source\_table](#module\_source\_table) | ../../ | n/a |

## Resources

| Name | Type |
|------|------|
| [random_pet.this](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/pet) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_backup_arn"></a> [backup\_arn](#input\_backup\_arn) | ARN of an on-demand DynamoDB backup to restore into a new table. No table is restored when null | `string` | `null` | no |
| <a name="input_restore_date_time"></a> [restore\_date\_time](#input\_restore\_date\_time) | Point in time, in RFC 3339 format, to restore the source table to. Defaults to the latest restorable time | `string` | `null` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_restored_by_arn_arn"></a> [restored\_by\_arn\_arn](#output\_restored\_by\_arn\_arn) | ARN of the table restored by source table ARN |
| <a name="output_restored_by_name_arn"></a> [restored\_by\_name\_arn](#output\_restored\_by\_name\_arn) | ARN of the table restored by source table name |
| <a name="output_restored_from_backup_arn"></a> [restored\_from\_backup\_arn](#output\_restored\_from\_backup\_arn) | ARN of the table restored from a backup. Null when no backup is given |
| <a name="output_source_table_arn"></a> [source\_table\_arn](#output\_source\_table\_arn) | ARN of the source table |
<!-- END_TF_DOCS -->
