# Security Group for RDS (Primary Region)
resource "aws_security_group" "rds_primary" {
  provider    = aws.primary
  name        = "${var.project_name}-rds-sg-primary"
  description = "Security group for RDS Primary"
  vpc_id      = var.primary_vpc_id

  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [var.primary_ecs_sg_id]
    description     = "PostgreSQL from ECS tasks"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-rds-sg-primary"
  }
}

# Security Group for RDS (DR Region)
resource "aws_security_group" "rds_dr" {
  provider    = aws.dr
  name        = "${var.project_name}-rds-sg-dr"
  description = "Security group for RDS DR"
  vpc_id      = var.dr_vpc_id

  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [var.dr_ecs_sg_id]
    description     = "PostgreSQL from ECS tasks"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-rds-sg-dr"
  }
}

# DB Subnet Group (Primary)
resource "aws_db_subnet_group" "primary" {
  provider   = aws.primary
  name       = "${var.project_name}-db-subnet-group-primary"
  subnet_ids = var.primary_private_subnet_ids

  tags = {
    Name = "${var.project_name}-db-subnet-group-primary"
  }
}

# DB Subnet Group (DR)
resource "aws_db_subnet_group" "dr" {
  provider   = aws.dr
  name       = "${var.project_name}-db-subnet-group-dr"
  subnet_ids = var.dr_private_subnet_ids

  tags = {
    Name = "${var.project_name}-db-subnet-group-dr"
  }
}

# Random Password
resource "random_password" "db_password" {
  length  = 16
  special = true
}

# Secrets Manager (Primary)
resource "aws_secretsmanager_secret" "db_password_primary" {
  provider                = aws.primary
  name                    = "${var.project_name}-db-password-primary"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "db_password_primary" {
  provider      = aws.primary
  secret_id     = aws_secretsmanager_secret.db_password_primary.id
  secret_string = random_password.db_password.result
}

# Secrets Manager (DR) - replicate secret
resource "aws_secretsmanager_secret" "db_password_dr" {
  provider                = aws.dr
  name                    = "${var.project_name}-db-password-dr"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "db_password_dr" {
  provider      = aws.dr
  secret_id     = aws_secretsmanager_secret.db_password_dr.id
  secret_string = random_password.db_password.result
}

# KMS Key for RDS Encryption (Primary)
resource "aws_kms_key" "rds_primary" {
  provider                = aws.primary
  description             = "KMS key for RDS encryption in primary region"
  deletion_window_in_days = 10

  tags = {
    Name = "${var.project_name}-rds-kms-primary"
  }
}

resource "aws_kms_alias" "rds_primary" {
  provider      = aws.primary
  name          = "alias/${var.project_name}-rds-primary"
  target_key_id = aws_kms_key.rds_primary.key_id
}

# KMS Key for RDS Encryption (DR)
resource "aws_kms_key" "rds_dr" {
  provider                = aws.dr
  description             = "KMS key for RDS encryption in DR region"
  deletion_window_in_days = 10

  tags = {
    Name = "${var.project_name}-rds-kms-dr"
  }
}

resource "aws_kms_alias" "rds_dr" {
  provider      = aws.dr
  name          = "alias/${var.project_name}-rds-dr"
  target_key_id = aws_kms_key.rds_dr.key_id
}

# RDS Primary Instance
resource "aws_db_instance" "primary" {
  provider               = aws.primary
  identifier             = "${var.project_name}-db-primary"
  engine                 = "postgres"
  engine_version         = "15.4"
  instance_class         = var.instance_class
  allocated_storage      = 20
  storage_encrypted      = true
  kms_key_id             = aws_kms_key.rds_primary.arn
  db_name                = var.database_name
  username               = var.database_username
  password               = random_password.db_password.result
  db_subnet_group_name   = aws_db_subnet_group.primary.name
  vpc_security_group_ids = [aws_security_group.rds_primary.id]
  publicly_accessible    = false
  skip_final_snapshot    = true
  multi_az               = true
  backup_retention_period = 7
  backup_window           = "03:00-04:00"

  tags = {
    Name = "${var.project_name}-db-primary"
  }
}

# RDS Read Replica (DR Region)
resource "aws_db_instance" "replica" {
  provider               = aws.dr
  identifier             = "${var.project_name}-db-replica"
  replicate_source_db    = aws_db_instance.primary.arn
  instance_class         = var.instance_class
  storage_encrypted      = true
  kms_key_id             = aws_kms_key.rds_dr.arn
  vpc_security_group_ids = [aws_security_group.rds_dr.id]
  publicly_accessible    = false
  skip_final_snapshot    = true
  backup_retention_period = 0  # Replica doesn't need separate backups

  tags = {
    Name = "${var.project_name}-db-replica"
  }
}