resource "aws_security_group" "app" {
  name        = "lab-app"
  description = "Application tier"
  vpc_id      = aws_vpc.db.id

  tags = { Name = "lab-app" }
}

resource "aws_security_group" "db" {
  name        = "lab-db"
  description = "PostgreSQL, reachable only from the application tier"
  vpc_id      = aws_vpc.db.id

  tags = { Name = "lab-db" }
}

resource "aws_vpc_security_group_ingress_rule" "db_from_app" {
  security_group_id            = aws_security_group.db.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "PostgreSQL from the app tier"
}

resource "aws_vpc_security_group_egress_rule" "app_to_db" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.db.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "App to PostgreSQL"
}

# VPC interface endpoints (SSM): reachable only from the app tier
resource "aws_security_group" "endpoints" {
  name        = "lab-endpoints"
  description = "VPC interface endpoints"
  vpc_id      = aws_vpc.db.id

  tags = { Name = "lab-endpoints" }
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_from_app" {
  security_group_id            = aws_security_group.endpoints.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "HTTPS from the app tier"
}

resource "aws_vpc_security_group_egress_rule" "app_to_endpoints" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.endpoints.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "App to the VPC endpoints"
}
