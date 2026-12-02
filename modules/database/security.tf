
resource "aws_security_group" "db" {
  name        = "${var.name}-db-sg"
  description = "postgres from app servers only"
  vpc_id      = var.vpc_id

  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [var.app_sg_id]
  }
  tags = { Name = "${var.name}-db-sg" }
}

resource "aws_security_group" "cache" {
  name        = "${var.name}-cache-sg"
  description = "redis from app servers only"
  vpc_id      = var.vpc_id


  ingress {
    from_port       = 6379
    to_port         = 6379
    protocol        = "tcp"
    security_groups = [var.app_sg_id]
  }

  tags = {
    Name = "${var.name}-cache-sg"
  }
}
