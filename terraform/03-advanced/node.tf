data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

data "aws_ssm_parameter" "al2023_arm" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

resource "aws_instance" "pg_node" {
  ami                         = data.aws_ssm_parameter.al2023_arm.value
  instance_type               = "t4g.micro"
  subnet_id                   = data.aws_subnets.default.ids[0]
  associate_public_ip_address = false

  metadata_options {
    http_tokens = "required" # IMDSv2 only
  }

  tags = {
    Name = "lab-pg-node-1"
    Role = "pg_node"
  }
}
