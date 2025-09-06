output "vpc_id" {
  value       = module.vpc.vpc_id
  description = "The ID of the VPC"
}

output "public_subnets" {
  value       = module.vpc.public_subnets
  description = "Public subnet IDs"
}

output "private_subnets" {
  value       = module.vpc.private_subnets
  description = "Private subnet IDs"
}

output "sg_alb_id" {
  value = aws_security_group.alb.id
}
output "sg_ecs_id" {
  value = aws_security_group.ecs.id
}
output "sg_rds_id" {
  value = aws_security_group.rds.id
}

output "alb_dns_name" {
  value       = aws_lb.app.dns_name
  description = "Public ALB DNS name"
}
output "ecr_repo_url" {
  value       = aws_ecr_repository.api.repository_url
  description = "ECR repository URL (use this for docker push)"
}

output "log_group_name" {
  value       = aws_cloudwatch_log_group.api.name
  description = "CloudWatch log group for ECS tasks"
}

output "ecs_cluster_name" { value = aws_ecs_cluster.this.name }

output "ecs_service_name" { value = aws_ecs_service.api.name }
output "ecs_taskdef_arn" { value = aws_ecs_task_definition.api.arn }
