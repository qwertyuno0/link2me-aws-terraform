resource "aws_ssm_parameter" "database_url" {
  name  = "/link2me/dev/DATABASE_URL"
  type  = "SecureString"
  value = "postgresql://${var.db_username}:${random_password.db.result}@${aws_db_instance.main.address}:5432/${var.db_name}?sslmode=no-verify"
}

resource "aws_ssm_parameter" "redis_url" {
  name  = "/link2me/dev/REDIS_URL"
  type  = "String"
  value = "redis://${aws_elasticache_cluster.main.cache_nodes[0].address}:6379"
}
