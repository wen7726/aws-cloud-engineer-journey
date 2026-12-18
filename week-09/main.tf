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
}

variable "my_ip_cidr" {
  description = "Your public IPv4 address as a /32 CIDR, e.g. 203.0.113.10/32"
  type        = string
}

data "aws_caller_identity" "current" {}

locals {
  image = "${data.aws_caller_identity.current.account_id}.dkr.ecr.us-east-1.amazonaws.com/property-api:latest"
  tags = {
    Project = "aws-cloud-engineer-journey"
    Week    = "9"
  }
}

# Public subnets only: the Fargate task gets a public IP to pull its image, so no NAT Gateway is needed.
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.8.1"

  name           = "training-vpc-w9"
  cidr           = "10.2.0.0/16"
  azs            = ["us-east-1a", "us-east-1b"]
  public_subnets = ["10.2.1.0/24", "10.2.2.0/24"]

  enable_nat_gateway = false
  tags               = local.tags
}

resource "aws_security_group" "task" {
  name        = "training-w9-task"
  description = "PropertyLite task: 8080 from my IP only"
  vpc_id      = module.vpc.vpc_id
  tags        = local.tags

  ingress {
    description = "PropertyLite from my IP"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  egress {
    description = "Pull image and send logs"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_cloudwatch_log_group" "task" {
  name              = "/ecs/property-api"
  retention_in_days = 1
  tags              = local.tags
}

resource "aws_ecs_cluster" "training" {
  name = "training-cluster"
  tags = local.tags
}

resource "aws_iam_role" "ecs_execution" {
  name = "ecs-task-execution-role"
  tags = local.tags
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_ecs_task_definition" "property_api" {
  family                   = "property-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  tags                     = local.tags

  # The image is built natively on an Apple Silicon Mac, so run it on ARM64 Fargate.
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }

  container_definitions = jsonencode([{
    name         = "property-api"
    image        = local.image
    essential    = true
    portMappings = [{ containerPort = 8080, hostPort = 8080 }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.task.name
        awslogs-region        = "us-east-1"
        awslogs-stream-prefix = "property-api"
      }
    }
  }])
}

resource "aws_ecs_service" "property_api" {
  name            = "property-api-service"
  cluster         = aws_ecs_cluster.training.id
  task_definition = aws_ecs_task_definition.property_api.arn
  desired_count   = 1
  launch_type     = "FARGATE"
  tags            = local.tags

  network_configuration {
    subnets          = module.vpc.public_subnets
    security_groups  = [aws_security_group.task.id]
    assign_public_ip = true
  }
}

output "image" {
  value = local.image
}
