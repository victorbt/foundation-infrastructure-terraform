output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.this.id
}

output "vpc_arn" {
  description = "VPC ARN."
  value       = aws_vpc.this.arn
}

output "vpc_cidr_block" {
  description = "VPC CIDR."
  value       = aws_vpc.this.cidr_block
}

output "azs" {
  description = "AZs, in the order every per-AZ list below follows."
  value       = var.azs
}

output "subnet_ids" {
  description = "Subnet IDs per tier (public, private, isolated), in AZ order."
  value       = { for tier in local.tiers : tier => [for az in var.azs : aws_subnet.this["${tier}-${az}"].id] }
}

output "subnet_cidr_blocks" {
  description = "Subnet CIDRs per tier, in AZ order."
  value       = { for tier in local.tiers : tier => [for az in var.azs : aws_subnet.this["${tier}-${az}"].cidr_block] }
}

output "route_table_ids" {
  description = "Route table of each subnet per tier, in AZ order (public and isolated share one table)."
  value = {
    public   = [for az in var.azs : aws_route_table.public.id]
    private  = [for az in var.azs : aws_route_table.private[az].id]
    isolated = [for az in var.azs : aws_route_table.isolated.id]
  }
}

output "private_nat_routes" {
  description = "Which NAT AZ each private AZ routes through (empty when nat_count = 0)."
  value       = local.private_nat_az
}

output "nat_instance_ids" {
  description = "NAT instance ID per AZ."
  value       = { for az, i in aws_instance.nat : az => i.id }
}

output "nat_public_ips" {
  description = "Egress IP per NAT AZ (the Elastic IP when nat_use_eip = true)."
  value       = { for az, i in aws_instance.nat : az => try(aws_eip.nat[az].public_ip, i.public_ip) }
}

output "nat_security_group_id" {
  description = "Security group of the NAT instances (null when nat_count = 0)."
  value       = try(aws_security_group.nat[0].id, null)
}
