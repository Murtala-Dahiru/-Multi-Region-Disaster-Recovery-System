terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}

# Primary Region Provider
provider "aws" {
  alias  = "primary"
  region = var.primary_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
      Region      = "primary"
    }
  }
}

# DR Region Provider
provider "aws" {
  alias  = "dr"
  region = var.dr_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
      Region      = "dr"
    }
  }
}

# Random suffix for unique resource names
resource "random_id" "suffix" {
  byte_length = 4
}

# SNS Topic for Alerts (Primary Region)
resource "aws_sns_topic" "alerts" {
  provider = aws.primary
  name     = "${var.project_name}-alerts"

  tags = {
    Name = "${var.project_name}-alerts"
  }
}

resource "aws_sns_topic_subscription" "alerts_email" {
  provider  = aws.primary
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Deploy Regional Stack to Primary Region
module "primary_stack" {
  source = "./modules/regional-stack"

  providers = {
    aws = aws.primary
  }

  project_name   = var.project_name
  environment    = var.environment
  region         = var.primary_region
  vpc_cidr       = var.primary_vpc_cidr
  is_primary     = true
  desired_count  = var.primary_desired_count
  task_cpu       = var.task_cpu
  task_memory    = var.task_memory
  db_endpoint    = module.rds.primary_endpoint
}

# Deploy Regional Stack to DR Region
module "dr_stack" {
  source = "./modules/regional-stack"

  providers = {
    aws = aws.dr
  }

  project_name   = var.project_name
  environment    = var.environment
  region         = var.dr_region
  vpc_cidr       = var.dr_vpc_cidr
  is_primary     = false
  desired_count  = 1  # DR runs minimal capacity
  task_cpu       = var.task_cpu
  task_memory    = var.task_memory
  db_endpoint    = module.rds.replica_endpoint
}

# RDS Cross-Region Setup
module "rds" {
  source = "./modules/rds-cross-region"

  providers = {
    aws.primary = aws.primary
    aws.dr      = aws.dr
  }

  project_name               = var.project_name
  primary_vpc_id             = module.primary_stack.vpc_id
  dr_vpc_id                  = module.dr_stack.vpc_id
  primary_private_subnet_ids = module.primary_stack.private_subnet_ids
  dr_private_subnet_ids      = module.dr_stack.private_subnet_ids
  primary_ecs_sg_id          = module.primary_stack.ecs_security_group_id
  dr_ecs_sg_id               = module.dr_stack.ecs_security_group_id
  instance_class             = var.db_instance_class
  database_name              = var.database_name
  database_username          = var.database_username
}

# S3 Cross-Region Replication
module "s3_replication" {
  source = "./modules/s3-replication"

  providers = {
    aws.primary = aws.primary
    aws.dr      = aws.dr
  }

  project_name = var.project_name
  suffix       = random_id.suffix.hex
}

# Route 53 Failover Configuration
module "route53_failover" {
  source = "./modules/route53-failover"

  providers = {
    aws = aws.primary
  }

  project_name         = var.project_name
  domain_name          = var.domain_name
  subdomain            = var.subdomain
  primary_alb_dns      = module.primary_stack.alb_dns_name
  primary_alb_zone_id  = module.primary_stack.alb_zone_id
  dr_alb_dns           = module.dr_stack.alb_dns_name
  dr_alb_zone_id       = module.dr_stack.alb_zone_id
  sns_topic_arn        = aws_sns_topic.alerts.arn
}

# ============================================================
# FAILOVER ORCHESTRATION LAMBDA
# ============================================================

# Package Lambda function
data "archive_file" "failover_lambda" {
  type        = "zip"
  source_dir  = "${path.module}/../lambda/failover-orchestrator"
  output_path = "${path.module}/.terraform/lambda-failover.zip"
}

# IAM Role for Lambda
resource "aws_iam_role" "failover_lambda" {
  provider = aws.dr
  name     = "${var.project_name}-failover-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-failover-lambda-role"
  }
}

# IAM Policy for Lambda
resource "aws_iam_role_policy" "failover_lambda" {
  provider = aws.dr
  role     = aws_iam_role.failover_lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "rds:PromoteReadReplica",
          "rds:DescribeDBInstances"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecs:UpdateService",
          "ecs:DescribeServices"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "sns:Publish"
        ]
        Resource = aws_sns_topic.alerts.arn
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "*"
      }
    ]
  })
}

# Lambda Function
resource "aws_lambda_function" "failover_orchestrator" {
  provider         = aws.dr
  filename         = data.archive_file.failover_lambda.output_path
  function_name    = "${var.project_name}-failover-orchestrator"
  role             = aws_iam_role.failover_lambda.arn
  handler          = "index.lambda_handler"
  source_code_hash = data.archive_file.failover_lambda.output_base64sha256
  runtime          = "python3.11"
  timeout          = 300

  environment {
    variables = {
      PRIMARY_REGION   = var.primary_region
      DR_REGION        = var.dr_region
      RDS_REPLICA_ID   = module.rds.replica_identifier
      ECS_CLUSTER      = module.dr_stack.ecs_cluster_name
      ECS_SERVICE      = module.dr_stack.ecs_service_name
      SNS_TOPIC_ARN    = aws_sns_topic.alerts.arn
    }
  }

  tags = {
    Name = "${var.project_name}-failover-orchestrator"
  }
}

# CloudWatch Log Group for Lambda
resource "aws_cloudwatch_log_group" "failover_lambda" {
  provider          = aws.dr
  name              = "/aws/lambda/${aws_lambda_function.failover_orchestrator.function_name}"
  retention_in_days = 7

  tags = {
    Name = "${var.project_name}-failover-lambda-logs"
  }
}

# EventBridge Rule to trigger Lambda on health check failure
resource "aws_cloudwatch_event_rule" "failover_trigger" {
  provider    = aws.dr
  name        = "${var.project_name}-failover-trigger"
  description = "Trigger failover when primary region health check fails"

  event_pattern = jsonencode({
    source      = ["aws.route53"]
    detail-type = ["Route 53 Health Check Status Change"]
    detail = {
      status = ["UNHEALTHY"]
      healthCheckId = [module.route53_failover.primary_health_check_id]
    }
  })

  tags = {
    Name = "${var.project_name}-failover-trigger"
  }
}

# EventBridge Target (Lambda)
resource "aws_cloudwatch_event_target" "failover_lambda" {
  provider  = aws.dr
  rule      = aws_cloudwatch_event_rule.failover_trigger.name
  target_id = "FailoverLambda"
  arn       = aws_lambda_function.failover_orchestrator.arn
}

# Lambda Permission for EventBridge
resource "aws_lambda_permission" "allow_eventbridge" {
  provider      = aws.dr
  statement_id  = "AllowExecutionFromEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.failover_orchestrator.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.failover_trigger.arn
}