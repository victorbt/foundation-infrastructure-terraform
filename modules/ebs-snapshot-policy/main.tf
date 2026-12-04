# Daily EBS snapshots (Data Lifecycle Manager) of every volume carrying target_tags.
# Self-managed databases on EC2 get a restore point without any agent on the node.

data "aws_partition" "current" {}

resource "aws_iam_role" "dlm" {
  name_prefix = substr("${var.name}-dlm-", 0, 38)
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "dlm.amazonaws.com" }
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "dlm" {
  role       = aws_iam_role.dlm.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AWSDataLifecycleManagerServiceRole"
}

resource "aws_dlm_lifecycle_policy" "this" {
  description        = "Daily snapshots of ${var.name} volumes"
  execution_role_arn = aws_iam_role.dlm.arn
  state              = "ENABLED"

  policy_details {
    resource_types = ["VOLUME"]
    target_tags    = var.target_tags

    schedule {
      name      = "daily"
      copy_tags = true

      create_rule {
        interval      = 24
        interval_unit = "HOURS"
        times         = [var.time_utc]
      }

      retain_rule {
        count = var.retention_days
      }

      tags_to_add = {
        SnapshotPolicy = var.name
      }
    }
  }

  tags = merge(var.tags, { Name = var.name })
}
