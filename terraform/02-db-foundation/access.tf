# Interface endpoints so a private instance can reach Systems Manager
resource "aws_vpc_endpoint" "ssm" {
  for_each = toset(["ssm", "ssmmessages", "ec2messages"])

  vpc_id              = aws_vpc.db.id
  service_name        = "com.amazonaws.${var.region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.app_a.id]
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true

  tags = { Name = "lab-${each.key}" }
}

# Latest Amazon Linux 2023 for ARM (t4g), published by AWS in SSM
data "aws_ssm_parameter" "al2023_arm" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

# The app role (lesson 21) also gets the SSM agent permissions
resource "aws_iam_role_policy_attachment" "app_ssm" {
  role       = aws_iam_role.app.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "app" {
  name = "lab-app-profile"
  role = aws_iam_role.app.name
}

# Admin host: no public IP, no inbound rule, reached only through Session Manager
resource "aws_instance" "admin" {
  ami                         = data.aws_ssm_parameter.al2023_arm.value
  instance_type               = "t4g.micro"
  subnet_id                   = aws_subnet.app_a.id
  vpc_security_group_ids      = [aws_security_group.app.id]
  iam_instance_profile        = aws_iam_instance_profile.app.name
  associate_public_ip_address = false

  metadata_options {
    http_tokens = "required" # IMDSv2 only
  }

  tags = { Name = "lab-admin" }

  depends_on = [aws_vpc_endpoint.ssm]
}
