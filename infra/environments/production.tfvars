environment = "production"
aws_region  = "us-east-1"

single_nat_gateway = false # one NAT per AZ for resilience

app_desired_count = 2
app_min_count     = 2
app_max_count     = 8
task_cpu          = 512
task_memory       = 1024

db_instance_class        = "db.t4g.medium"
db_multi_az              = true
db_backup_retention_days = 30
db_deletion_protection   = true

log_retention_days = 90
