variable "replica_regions" {
  description = "Regions to replicate the table to. Leave empty for the first apply, then add the Regions in a second apply"
  type        = list(string)
  default     = []
}
