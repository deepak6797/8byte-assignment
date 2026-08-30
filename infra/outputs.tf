output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_app_subnet_ids" {
  value = aws_subnet.private_app[*].id
}

output "private_db_subnet_ids" {
  value = aws_subnet.private_db[*].id
}

output "alb_dns_name" {
  description = "Public DNS name of the load balancer - the application entry point"
  value       = aws_lb.main.dns_name
}

output "ecs_cluster_name" {
  value = aws_ecs_cluster.main.name
}

output "ecs_service_name" {
  value = aws_ecs_service.app.name
}

output "ecr_repository_url" {
  description = "Push built images here; the CI/CD pipeline uses this URL"
  value       = aws_ecr_repository.app.repository_url
}

output "rds_endpoint" {
  description = "RDS connection endpoint (host:port)"
  value       = aws_db_instance.main.endpoint
}

output "rds_instance_identifier" {
  value = aws_db_instance.main.identifier
}

output "db_credentials_secret_arn" {
  description = "Secrets Manager ARN holding DB connection details"
  value       = aws_secretsmanager_secret.db_credentials.arn
}

output "sns_alarm_topic_arn" {
  value = aws_sns_topic.alarms.arn
}

output "cloudwatch_dashboard_urls" {
  value = [
    "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards:name=${aws_cloudwatch_dashboard.infra_db.dashboard_name}",
    "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards:name=${aws_cloudwatch_dashboard.application.dashboard_name}",
  ]
}
