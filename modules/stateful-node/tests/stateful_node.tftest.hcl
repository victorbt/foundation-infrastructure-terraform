mock_provider "aws" {
  override_during = plan

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}

variables {
  name               = "foundation-staging-postgresql-a"
  subnet_id          = "subnet-a"
  availability_zone  = "mx-central-1a"
  security_group_ids = ["sg-123"]
  data_volume_size   = 80
  data_directories = [
    { path = "postgresql", owner = "999:999", mode = "700" },
    { path = "etcd" },
  ]
  namespace_id   = "ns-123"
  namespace_name = "staging.foundation.internal"
  service_name   = "postgresql-a"
  volume_tags    = { SnapshotPolicy = "foundation-staging-postgresql" }
}

run "data_volume_is_encrypted_gp3_in_the_same_az" {
  command = plan

  assert {
    condition     = aws_ebs_volume.data.encrypted && aws_ebs_volume.data.type == "gp3" && aws_ebs_volume.data.availability_zone == "mx-central-1a" && aws_ebs_volume.data.size == 80
    error_message = "Data volume must be encrypted gp3 in the node's AZ."
  }

  assert {
    condition     = aws_ebs_volume.data.tags["SnapshotPolicy"] == "foundation-staging-postgresql"
    error_message = "Volume tags (snapshot policy target) must land on the data volume."
  }
}

run "user_data_creates_the_engine_directories" {
  command = plan

  assert {
    condition     = strcontains(aws_instance.this.user_data, "chown 999:999 \"$MOUNT_POINT/postgresql\"") && strcontains(aws_instance.this.user_data, "chmod 700 \"$MOUNT_POINT/postgresql\"")
    error_message = "User data must create each data directory with its owner and mode."
  }

  assert {
    condition     = strcontains(aws_instance.this.user_data, "blkid \"$DEVICE\" >/dev/null 2>&1 || mkfs.xfs")
    error_message = "The volume must only be formatted when it has no filesystem."
  }

  assert {
    condition     = aws_instance.this.metadata_options[0].http_tokens == "required" && aws_instance.this.root_block_device[0].encrypted
    error_message = "Nodes require IMDSv2 and an encrypted root volume."
  }
}

run "registers_in_cloud_map" {
  command = plan

  assert {
    condition     = length(aws_service_discovery_service.this) == 1 && output.dns_name == "postgresql-a.staging.foundation.internal"
    error_message = "The node must register as <service>.<namespace>."
  }
}

run "registration_is_optional" {
  command = plan

  variables {
    namespace_id = null
  }

  assert {
    condition     = length(aws_service_discovery_service.this) == 0 && output.dns_name == null
    error_message = "Without a namespace nothing is registered."
  }
}
