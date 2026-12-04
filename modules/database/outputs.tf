output "db_endpoint" {
  value = aws_db_instance.main.address
}

output "redis_endpoint" {
  value = aws_elasticache_cluster.main.cache_nodes[0].address
}

output "ssm_parameter_arns" {
  value = [
    aws_ssm_parameter.database_url.arn,
    aws_ssm_parameter.redis_url.arn,
  ]
}

output "db_instance_id" {
  value = aws_db_instance.main.identifier
}

output "redis_cluster_id" {
  value = aws_elasticache_cluster.main.cluster_id
}
