locals {
  name = "${var.project_name}-${var.env}"
}

# get available AZs
data "aws_availability_zones" "available" {
  state = "available"
}

# VPC + subnets + NAT
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = "${local.name}-vpc"
  cidr = var.vpc_cidr

  azs             = slice(data.aws_availability_zones.available.names, 0, 2)
  public_subnets  = var.public_subnet_cidrs
  private_subnets = var.private_subnet_cidrs

  enable_nat_gateway   = true
  single_nat_gateway   = true # cheaper for dev
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Project = var.project_name
    Env     = var.env
  }
}
# ALB SG: open :80 to the world, egress anywhere
resource "aws_security_group" "alb" {
  name        = "${local.name}-alb-sg"
  description = "ALB ingress :80 from internet"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description      = "HTTP from anywhere"
    from_port        = 80
    to_port          = 80
    protocol         = "tcp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"] # remove if you don't use IPv6
  }

  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = { Name = "${local.name}-alb-sg", Project = var.project_name, Env = var.env }
}

# ECS SG: only ALB can hit the app on :8080; egress anywhere for DB/updates
resource "aws_security_group" "ecs" {
  name        = "${local.name}-ecs-sg"
  description = "ECS service ingress from ALB on :8080"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description     = "ALB to app :8080"
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = { Name = "${local.name}-ecs-sg", Project = var.project_name, Env = var.env }
}

# RDS SG: only ECS can reach Postgres on :5432; egress anywhere (default)
resource "aws_security_group" "rds" {
  name        = "${local.name}-rds-sg"
  description = "RDS ingress from ECS on :5432"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description     = "ECS to Postgres :5432"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.ecs.id]
  }

  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = { Name = "${local.name}-rds-sg", Project = var.project_name, Env = var.env }
}

# ALB in public subnets, open :80 via alb SG from Step 2
resource "aws_lb" "app" {
  name               = "${local.name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = module.vpc.public_subnets
  idle_timeout       = 60

  tags = { Project = var.project_name, Env = var.env }
}

# Target group for ECS tasks (IP mode because Fargate)
resource "aws_lb_target_group" "api" {
  name        = "${local.name}-tg"
  port        = 8080
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = module.vpc.vpc_id

  health_check {
    enabled             = true
    path                = "/health"
    matcher             = "200-399"
    healthy_threshold   = 2
    unhealthy_threshold = 5
    timeout             = 5
    interval            = 30
  }

  tags = { Project = var.project_name, Env = var.env }
}

# Listener on :80 that forwards to the TG
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }
}

# ---------------------------
# ECR repository for app image
# ---------------------------
resource "aws_ecr_repository" "api" {
  name = "${local.name}-api"

  image_scanning_configuration {
    scan_on_push = true
  }

  force_delete = true # lets you clean up easily in dev

  tags = {
    Project = var.project_name
    Env     = var.env
  }
}

# ---------------------------
# CloudWatch log group for ECS tasks
# ---------------------------
resource "aws_cloudwatch_log_group" "api" {
  name              = "/ecs/${local.name}-api"
  retention_in_days = 7 # keep logs for 7 days (cheap for dev)
}
# ---------- DB subnets (use private subnets) ----------
resource "aws_db_subnet_group" "app" {
  name       = "${local.name}-db-subnets"
  subnet_ids = module.vpc.private_subnets

  tags = {
    Name    = "${local.name}-db-subnets"
    Project = var.project_name
    Env     = var.env
  }
}

# ---------- DB admin password (random, not in state as plain var) ----------
resource "random_password" "db" {
  length  = 20
  special = true
}

# ---------- RDS Postgres ----------
resource "aws_db_instance" "app" {
  identifier            = "${local.name}-db"
  engine                = "postgres"
  instance_class        = var.db_instance_class # e.g., db.t2.micro (free-tier)
  allocated_storage     = 20                    # free-tier friendly
  max_allocated_storage = 20                    # avoid autoscaling storage in dev
  username              = var.db_username
  password              = random_password.db.result
  db_name               = var.db_name

  db_subnet_group_name   = aws_db_subnet_group.app.name
  vpc_security_group_ids = [aws_security_group.rds.id]

  publicly_accessible = false
  multi_az            = false
  deletion_protection = false
  skip_final_snapshot = true # dev convenience

  backup_retention_period         = 1              # keep tiny for dev
  enabled_cloudwatch_logs_exports = ["postgresql"] # optional

  tags = {
    Project = var.project_name
    Env     = var.env
  }
}

# ---------- Build a SQLAlchemy DATABASE_URL and store in Secrets Manager ----------
locals {
  database_url = "postgresql+psycopg2://${var.db_username}:${random_password.db.result}@${aws_db_instance.app.address}:${aws_db_instance.app.port}/${var.db_name}"
}

resource "aws_secretsmanager_secret" "db_url" {
  name = "${local.name}-database-url"
  tags = { Project = var.project_name, Env = var.env }
}

resource "aws_secretsmanager_secret_version" "db_url" {
  secret_id     = aws_secretsmanager_secret.db_url.id
  secret_string = local.database_url
}

# ECS cluster
resource "aws_ecs_cluster" "this" {
  name = "${local.name}-cluster"
}

# Trust policy for ECS tasks
data "aws_iam_policy_document" "assume_task" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

# Execution role: pull images, push logs
resource "aws_iam_role" "task_execution" {
  name               = "${local.name}-task-exec"
  assume_role_policy = data.aws_iam_policy_document.assume_task.json
}

resource "aws_iam_role_policy_attachment" "exec_managed" {
  role       = aws_iam_role.task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Extra permission: read the DATABASE_URL secret
data "aws_iam_policy_document" "exec_extra" {
  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.db_url.arn]
  }
}

resource "aws_iam_policy" "exec_extra" {
  name   = "${local.name}-task-exec-extra"
  policy = data.aws_iam_policy_document.exec_extra.json
}

resource "aws_iam_role_policy_attachment" "exec_extra_attach" {
  role       = aws_iam_role.task_execution.name
  policy_arn = aws_iam_policy.exec_extra.arn
}

# Optional: app task role (least-privilege; empty for now)
resource "aws_iam_role" "task_role" {
  name               = "${local.name}-task-role"
  assume_role_policy = data.aws_iam_policy_document.assume_task.json
}

# ---------------------------
# ECS Task Definition
# ---------------------------
resource "aws_ecs_task_definition" "api" {
  family                   = "${local.name}-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"

  execution_role_arn = aws_iam_role.task_execution.arn
  task_role_arn      = aws_iam_role.task_role.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name      = "api",
      image     = "${aws_ecr_repository.api.repository_url}:latest",
      essential = true,
      portMappings = [
        { containerPort = 8080, hostPort = 8080, protocol = "tcp" }
      ],
      environment = [
        { name = "APP_ENV", value = var.env }
      ],
      secrets = [
        { name = "DATABASE_URL", valueFrom = aws_secretsmanager_secret_version.db_url.arn }
      ],
      logConfiguration = {
        logDriver = "awslogs",
        options = {
          awslogs-group         = aws_cloudwatch_log_group.api.name,
          awslogs-region        = var.aws_region,
          awslogs-stream-prefix = "ecs"
        }
      },
      healthCheck = {
        command     = ["CMD-SHELL", "curl -f http://localhost:8080/health || exit 1"],
        interval    = 30,
        timeout     = 5,
        retries     = 3,
        startPeriod = 10
      }
    }
  ])
}

# ---------------------------
# ECS Service behind ALB
# ---------------------------
resource "aws_ecs_service" "api" {
  name            = "${local.name}-svc"
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.api.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  health_check_grace_period_seconds  = 60

  network_configuration {
    assign_public_ip = false
    subnets          = module.vpc.private_subnets
    security_groups  = [aws_security_group.ecs.id]
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.api.arn
    container_name   = "api"
    container_port   = 8080
  }

  depends_on = [aws_lb_listener.http]
}
