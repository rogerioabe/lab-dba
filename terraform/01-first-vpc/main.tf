# The availability zones of the region, read from AWS (a data source creates nothing)
data "aws_availability_zones" "available" {
  state = "available"
}

resource "aws_vpc" "lab" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "lab-dba-vpc"
    Tier = "database"
  }
}

# Two private subnets in two different zones: where the databases of lessons 21-22 will live
resource "aws_subnet" "db_a" {
  vpc_id            = aws_vpc.lab.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 1)
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = {
    Name = "lab-dba-db-a"
  }
}

resource "aws_subnet" "db_b" {
  vpc_id            = aws_vpc.lab.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 2)
  availability_zone = data.aws_availability_zones.available.names[1]

  tags = {
    Name = "lab-dba-db-b"
  }
}
