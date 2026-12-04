variable "name" {
  description = "Node name (e.g. foundation-staging-postgresql-a). Also the EC2 Name tag, which Ansible inventories look up."
  type        = string
}

variable "subnet_id" {
  description = "Private subnet of the node."
  type        = string
}

variable "availability_zone" {
  description = "AZ of the subnet (the data volume must live in the same AZ)."
  type        = string
}

variable "security_group_ids" {
  description = "Security groups of the node."
  type        = list(string)
}

variable "instance_type" {
  description = "Instance type. Graviton (t4g) by default; change ami_ssm_parameter for x86."
  type        = string
  default     = "t4g.nano"
}

variable "ami_ssm_parameter" {
  description = "Public SSM parameter that resolves the AMI (Amazon Linux 2023)."
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

variable "root_volume_size" {
  description = "Root volume (GiB)."
  type        = number
  default     = 10
}

variable "data_volume_size" {
  description = "Data volume (GiB), mounted at /mnt/external."
  type        = number
}

variable "data_volume_iops" {
  description = "gp3 IOPS (null = baseline 3000)."
  type        = number
  default     = null
}

variable "data_volume_throughput" {
  description = "gp3 throughput MiB/s (null = baseline 125)."
  type        = number
  default     = null
}

variable "data_directories" {
  description = "Directories created under /mnt/external on first boot, with owner (uid:gid) and mode."
  type = list(object({
    path  = string
    owner = optional(string, "root:root")
    mode  = optional(string, "755")
  }))
  default = []
}

variable "namespace_id" {
  description = "Cloud Map namespace where the node registers its private IP (null = no registration)."
  type        = string
  default     = null
}

variable "namespace_name" {
  description = "Cloud Map namespace name (for the dns_name output)."
  type        = string
  default     = null
}

variable "service_name" {
  description = "Cloud Map service name, i.e. the DNS label (postgresql -> postgresql.<namespace>)."
  type        = string
  default     = null
}

variable "dns_ttl" {
  description = "TTL of the Cloud Map A record (low so failovers propagate fast)."
  type        = number
  default     = 10
}

variable "disable_api_termination" {
  description = "Protect the instance from being terminated through the API."
  type        = bool
  default     = false
}

variable "volume_tags" {
  description = "Extra tags for the data volume only (e.g. the tag a snapshot policy targets)."
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Extra tags (provider default_tags are merged automatically)."
  type        = map(string)
  default     = {}
}
