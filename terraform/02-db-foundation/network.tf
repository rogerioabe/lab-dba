data "aws_availability_zones" "available" {
  state = "available"
}

resource "aws_vpc" "db" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "lab-db-vpc" }
}

# Application subnet (where the app would run)
resource "aws_subnet" "app_a" {
  vpc_id            = aws_vpc.db.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 1) # 10.21.1.0/24
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = { Name = "lab-app-a" }
}

# Database subnets: two AZs, required by RDS
resource "aws_subnet" "db_a" {
  vpc_id            = aws_vpc.db.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 11) # 10.21.11.0/24
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = { Name = "lab-db-a" }
}

resource "aws_subnet" "db_b" {
  vpc_id            = aws_vpc.db.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 12) # 10.21.12.0/24
  availability_zone = data.aws_availability_zones.available.names[1]

  tags = { Name = "lab-db-b" }
}

# Private route table: only the implicit "local" route, no internet
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.db.id

  tags = { Name = "lab-private-rt" }
}

resource "aws_route_table_association" "app_a" {
  subnet_id      = aws_subnet.app_a.id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "db_a" {
  subnet_id      = aws_subnet.db_a.id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "db_b" {
  subnet_id      = aws_subnet.db_b.id
  route_table_id = aws_route_table.private.id
}

# The set of subnets RDS may use (lesson 22)
resource "aws_db_subnet_group" "db" {
  name       = "lab-db-subnets"
  subnet_ids = [aws_subnet.db_a.id, aws_subnet.db_b.id]

  tags = { Name = "lab-db-subnets" }
}
