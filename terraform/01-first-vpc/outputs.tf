output "vpc_id" {
  description = "ID of the lab VPC"
  value       = aws_vpc.lab.id
}

output "db_subnet_ids" {
  description = "IDs of the two private subnets for databases"
  value       = [aws_subnet.db_a.id, aws_subnet.db_b.id]
}

output "db_subnet_zones" {
  description = "Availability zone of each subnet"
  value       = [aws_subnet.db_a.availability_zone, aws_subnet.db_b.availability_zone]
}
