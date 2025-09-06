# -------------------------------------------------------------------
# Project / Environment
# -------------------------------------------------------------------
variable "project_name" {
  description = "Project name prefix (used in resource names/tags)"
  type        = string
  default     = "prod-ready-flask"
}

variable "env" {
  description = "Environment name (e.g., dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

# -------------------------------------------------------------------
# Networking
# -------------------------------------------------------------------
variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "List of CIDRs for public subnets (one per AZ)"
  type        = list(string)
  default     = ["10.0.0.0/24", "10.0.1.0/24"]
}

variable "private_subnet_cidrs" {
  description = "List of CIDRs for private subnets (one per AZ)"
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.11.0/24"]
}

# -------------------------------------------------------------------
# Database
# -------------------------------------------------------------------
variable "db_name" {
  description = "Postgres database name"
  type        = string
  default     = "app"
}

variable "db_username" {
  description = "Postgres admin username"
  type        = string
  default     = "appuser"
}

variable "db_instance_class" {
  description = "RDS instance class (choose burstable for dev)"
  type        = string
  default     = "db.t3.micro"
}

