resource "random_password" "db" {
  length  = 24
  special = false
}

resource "aws_db_subnet_group" "main" {
  name       = "${var.name}-db-subnets"
  subnet_ids = var.subnet_ids
}


resource "aws_db_instance" "main" {
  identifier        = "${var.name}-pg"
  allocated_storage = 20
  db_name           = var.db_name
  engine            = "postgres"
  engine_version    = "16"
  instance_class    = "db.t3.micro"

  username = var.db_username
  password = random_password.db.result

  storage_type      = "gp3"
  storage_encrypted = true

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  multi_az               = false



  backup_retention_period = 0
  skip_final_snapshot     = true
  deletion_protection     = false

}
