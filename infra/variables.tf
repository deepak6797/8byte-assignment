variable "project_name" {
  description = "Short name used as a prefix for all resources"
  type        = string
  default     = "todo-app"
}

variable "environment" {
  description = "Deployment environment (staging|production)"
  type        = string
  default     = "staging"

  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "environment must be one of: staging, production."
  }
}

variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

# --- Networking ---

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zone_count" {
  description = "Number of AZs to spread public/private subnets across"
  type        = number
  default     = 2
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets (one per AZ)"
  type        = list(string)
  default     = ["10.0.0.0/24", "10.0.1.0/24"]
}

variable "private_app_subnet_cidrs" {
  description = "CIDR blocks for private application subnets (one per AZ)"
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.11.0/24"]
}

variable "private_db_subnet_cidrs" {
  description = "CIDR blocks for private database subnets (one per AZ)"
  type        = list(string)
  default     = ["10.0.20.0/24", "10.0.21.0/24"]
}

variable "single_nat_gateway" {
  description = "Use a single shared NAT Gateway instead of one per AZ (cheaper, less resilient - fine for staging)"
  type        = bool
  default     = true
}

# --- Application / ECS ---

variable "container_image" {
  description = "Full container image URI (ECR repo:tag) to deploy. Defaults to a placeholder; the CI/CD pipeline overrides this per deploy."
  type        = string
  default     = "public.ecr.aws/docker/library/nginx:stable-alpine"
}

variable "container_port" {
  description = "Port the application container listens on"
  type        = number
  default     = 3000
}

variable "task_cpu" {
  description = "Fargate task vCPU units (256 = .25 vCPU)"
  type        = number
  default     = 256
}

variable "task_memory" {
  description = "Fargate task memory (MiB)"
  type        = number
  default     = 512
}

variable "app_desired_count" {
  description = "Desired number of running application tasks"
  type        = number
  default     = 2
}

variable "app_min_count" {
  description = "Minimum tasks for autoscaling"
  type        = number
  default     = 2
}

variable "app_max_count" {
  description = "Maximum tasks for autoscaling"
  type        = number
  default     = 6
}

# --- Database ---

variable "db_engine_version" {
  description = "PostgreSQL engine version"
  type        = string
  default     = "16.4"
}

variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t4g.micro"
}

variable "db_allocated_storage" {
  description = "Allocated storage for RDS, in GB"
  type        = number
  default     = 20
}

variable "db_max_allocated_storage" {
  description = "Upper bound for RDS storage autoscaling, in GB"
  type        = number
  default     = 100
}

variable "db_name" {
  description = "Initial database name"
  type        = string
  default     = "tododb"
}

variable "db_username" {
  description = "Master username for RDS (password is generated and stored in Secrets Manager, not set here)"
  type        = string
  default     = "app_admin"
}

variable "db_multi_az" {
  description = "Enable Multi-AZ for RDS (recommended for production)"
  type        = bool
  default     = false
}

variable "db_backup_retention_days" {
  description = "Number of days to retain automated RDS backups"
  type        = number
  default     = 7
}

variable "db_deletion_protection" {
  description = "Prevent accidental RDS deletion"
  type        = bool
  default     = false
}

# --- Observability ---

variable "log_retention_days" {
  description = "CloudWatch Logs retention period, in days"
  type        = number
  default     = 30
}

variable "alarm_notification_emails" {
  description = "Email addresses subscribed to the CloudWatch alarms SNS topic"
  type        = list(string)
  default     = []
}
