environment = "staging"
aws_region  = "us-east-1"

single_nat_gateway = true

app_desired_count = 1
app_min_count     = 1
app_max_count     = 3
task_cpu          = 256
task_memory       = 512

db_instance_class        = "db.t4g.micro"
db_multi_az              = false
db_backup_retention_days = 3
db_deletion_protection   = false

log_retention_days = 14
