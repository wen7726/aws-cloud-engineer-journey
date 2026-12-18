terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = {
      Project = "aws-cloud-engineer-journey"
      Week    = "12"
    }
  }
}

variable "alert_email" {
  description = "Email address for CloudWatch alarm notifications"
  type        = string
}

variable "allowed_cidr" {
  description = "Your public IPv4 as a /32; the only source allowed to reach the load balancer"
  type        = string
}

variable "app_secret" {
  description = "Value stored in Secrets Manager and injected into the task at runtime"
  type        = string
  sensitive   = true
}

variable "github_repo" {
  type    = string
  default = "wen7726/aws-cloud-engineer-journey"
}

variable "enable_cicd" {
  description = "Create the GitHub OIDC provider and deploy role"
  type        = bool
  default     = true
}

variable "desired_count" {
  type    = number
  default = 2
}

data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  image      = "${local.account_id}.dkr.ecr.us-east-1.amazonaws.com/property-api:latest"
  cluster    = "capstone-cluster"
  service    = "property-api-service"
  seed = {
    R100001 = { city = "Sacramento", beds = 3, price = 450000 }
    R100002 = { city = "Sacramento", beds = 2, price = 550000 }
    R100003 = { city = "San Jose", beds = 4, price = 1400000 }
    R100004 = { city = "San Jose", beds = 3, price = 1300000 }
    R100005 = { city = "San Diego", beds = 3, price = 850000 }
  }
}

# ---------------------------------------------------------------- Network (Week 5)
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.8.1"

  name            = "capstone-vpc"
  cidr            = "10.3.0.0/16"
  azs             = ["us-east-1a", "us-east-1b"]
  public_subnets  = ["10.3.1.0/24", "10.3.2.0/24"]
  private_subnets = ["10.3.101.0/24", "10.3.102.0/24"]

  enable_nat_gateway = true
  single_nat_gateway = true
}

# ---------------------------------------------------------------- Registry (Week 9)
resource "aws_ecr_repository" "app" {
  name         = "property-api"
  force_delete = true
  image_scanning_configuration {
    scan_on_push = true
  }
}

# ---------------------------------------------------------------- Data (Week 4/7), synthetic records only
resource "aws_dynamodb_table" "properties" {
  name         = "Properties"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "L_ListingID"

  attribute {
    name = "L_ListingID"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }
}

resource "aws_dynamodb_table_item" "seed" {
  for_each   = local.seed
  table_name = aws_dynamodb_table.properties.name
  hash_key   = aws_dynamodb_table.properties.hash_key
  item = jsonencode({
    L_ListingID   = { S = each.key }
    L_City        = { S = each.value.city }
    L_Keyword2    = { N = tostring(each.value.beds) }
    L_SystemPrice = { N = tostring(each.value.price) }
  })
}

# ---------------------------------------------------------------- Secrets (Week 12 depth item)
resource "aws_secretsmanager_secret" "app_config" {
  name                    = "property-api/app-config"
  recovery_window_in_days = 0 # lab only: delete immediately on destroy
}

resource "aws_secretsmanager_secret_version" "app_config" {
  secret_id     = aws_secretsmanager_secret.app_config.id
  secret_string = jsonencode({ api_token = var.app_secret })
}

# ---------------------------------------------------------------- Security groups
resource "aws_security_group" "alb" {
  name        = "capstone-alb"
  description = "ALB: HTTP from my IP only"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description = "HTTP from my IP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "app" {
  name        = "capstone-app"
  description = "App tasks: 8080 from the ALB only"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description     = "From the ALB"
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }
  egress {
    description = "ECR, Secrets Manager, DynamoDB, CloudWatch via NAT"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# ---------------------------------------------------------------- Load balancer (Week 6 pattern)
resource "aws_lb" "app" {
  name               = "capstone-alb"
  load_balancer_type = "application"
  internal           = false
  subnets            = module.vpc.public_subnets
  security_groups    = [aws_security_group.alb.id]
}

resource "aws_lb_target_group" "app" {
  name                 = "capstone-tg"
  port                 = 8080
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = module.vpc.vpc_id
  deregistration_delay = 10

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

# ---------------------------------------------------------------- ECS on Fargate (Week 9)
resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/property-api-capstone"
  retention_in_days = 3
}

resource "aws_ecs_cluster" "app" {
  name = local.cluster
  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

data "aws_iam_policy_document" "ecs_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "execution" {
  name               = "capstone-task-execution-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Lets ECS read exactly one secret when it starts a task.
resource "aws_iam_role_policy" "execution_secret" {
  name = "read-app-config-secret"
  role = aws_iam_role.execution.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = aws_secretsmanager_secret.app_config.arn
    }]
  })
}

resource "aws_iam_role" "task" {
  name               = "capstone-task-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

resource "aws_iam_role_policy" "task_data" {
  name = "read-properties-table"
  role = aws_iam_role.task.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["dynamodb:GetItem", "dynamodb:Scan"]
      Resource = aws_dynamodb_table.properties.arn
    }]
  })
}

resource "aws_ecs_task_definition" "app" {
  family                   = "property-api-capstone"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }

  container_definitions = jsonencode([{
    name         = "property-api"
    image        = local.image
    essential    = true
    portMappings = [{ containerPort = 8080, hostPort = 8080 }]
    environment  = [{ name = "TABLE_NAME", value = aws_dynamodb_table.properties.name }]
    # Pulled from Secrets Manager at task start; never present in plaintext in this definition.
    secrets = [{ name = "APP_CONFIG_SECRET", valueFrom = aws_secretsmanager_secret.app_config.arn }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.app.name
        awslogs-region        = "us-east-1"
        awslogs-stream-prefix = "property-api"
      }
    }
  }])
}

resource "aws_ecs_service" "app" {
  name                              = local.service
  cluster                           = aws_ecs_cluster.app.id
  task_definition                   = aws_ecs_task_definition.app.arn
  desired_count                     = var.desired_count
  launch_type                       = "FARGATE"
  health_check_grace_period_seconds = 30

  network_configuration {
    subnets          = module.vpc.private_subnets
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "property-api"
    container_port   = 8080
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  depends_on = [aws_lb_listener.http, aws_iam_role_policy.execution_secret]
}

# ---------------------------------------------------------------- Observability (Week 11)
resource "aws_sns_topic" "alerts" {
  name = "property-api-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  alarm_name          = "property-api-capstone-high-cpu"
  namespace           = "AWS/ECS"
  metric_name         = "CPUUtilization"
  dimensions          = { ClusterName = local.cluster, ServiceName = local.service }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = 70
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [aws_sns_topic.alerts.arn]
}

resource "aws_cloudwatch_metric_alarm" "unhealthy_hosts" {
  alarm_name          = "property-api-capstone-unhealthy-hosts"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "UnHealthyHostCount"
  dimensions          = { TargetGroup = aws_lb_target_group.app.arn_suffix, LoadBalancer = aws_lb.app.arn_suffix }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
}

resource "aws_cloudwatch_dashboard" "app" {
  dashboard_name = "property-api-capstone"
  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          title   = "ECS CPU utilization"
          region  = "us-east-1"
          period  = 60
          stat    = "Average"
          metrics = [["AWS/ECS", "CPUUtilization", "ClusterName", local.cluster, "ServiceName", local.service]]
        }
      },
      {
        type = "metric", x = 12, y = 0, width = 12, height = 6
        properties = {
          title   = "Healthy and unhealthy targets"
          region  = "us-east-1"
          period  = 60
          stat    = "Maximum"
          metrics = [
            ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", aws_lb_target_group.app.arn_suffix, "LoadBalancer", aws_lb.app.arn_suffix],
            ["AWS/ApplicationELB", "UnHealthyHostCount", "TargetGroup", aws_lb_target_group.app.arn_suffix, "LoadBalancer", aws_lb.app.arn_suffix]
          ]
        }
      },
      {
        type = "metric", x = 0, y = 6, width = 12, height = 6
        properties = {
          title   = "ALB requests"
          region  = "us-east-1"
          period  = 60
          stat    = "Sum"
          metrics = [["AWS/ApplicationELB", "RequestCount", "LoadBalancer", aws_lb.app.arn_suffix]]
        }
      }
    ]
  })
}

# ---------------------------------------------------------------- CI/CD (Week 10)
resource "aws_iam_openid_connect_provider" "github" {
  count           = var.enable_cicd ? 1 : 0
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1"]
}

resource "aws_iam_role" "deploy" {
  count = var.enable_cicd ? 1 : 0
  name  = "capstone-github-deploy-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github[0].arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:${var.github_repo}:ref:refs/heads/main"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "deploy" {
  count = var.enable_cicd ? 1 : 0
  name  = "deploy-property-api"
  role  = aws_iam_role.deploy[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = "ecr:GetAuthorizationToken", Resource = "*" },
      {
        Effect = "Allow"
        Action = ["ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart",
        "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
        Resource = aws_ecr_repository.app.arn
      },
      {
        Effect   = "Allow"
        Action   = ["ecs:UpdateService", "ecs:DescribeServices"]
        Resource = aws_ecs_service.app.id
      }
    ]
  })
}

# ---------------------------------------------------------------- Outputs
output "alb_dns" { value = aws_lb.app.dns_name }
output "target_group_arn" { value = aws_lb_target_group.app.arn }
output "ecr_repository" { value = aws_ecr_repository.app.repository_url }
output "sns_topic_arn" { value = aws_sns_topic.alerts.arn }
output "deploy_role_arn" { value = var.enable_cicd ? aws_iam_role.deploy[0].arn : null }
