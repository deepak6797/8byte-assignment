#!/usr/bin/env bash
# Manual backup/restore helpers for the RDS instance provisioned by infra/.
# Automated backups already happen via RDS automated snapshots + AWS Backup
# (see infra/rds.tf and infra/backup.tf); this script is for the ad-hoc
# "I need a snapshot right now before this migration" or "restore to a point
# in time" cases that a schedule doesn't cover.
set -euo pipefail

usage() {
  cat <<EOF
Usage:
  $0 snapshot <db-instance-identifier>
  $0 list <db-instance-identifier>
  $0 restore-to-point-in-time <db-instance-identifier> <target-time-utc> <new-instance-identifier>

Examples:
  $0 snapshot todo-app-staging-db
  $0 list todo-app-staging-db
  $0 restore-to-point-in-time todo-app-production-db "2026-08-29T03:00:00Z" todo-app-production-db-restored
EOF
  exit 1
}

[ $# -ge 2 ] || usage
cmd=$1
db_id=$2

case "$cmd" in
  snapshot)
    snapshot_id="${db_id}-manual-$(date -u +%Y%m%d%H%M%S)"
    echo "Creating manual snapshot: $snapshot_id"
    aws rds create-db-snapshot \
      --db-instance-identifier "$db_id" \
      --db-snapshot-identifier "$snapshot_id"
    aws rds wait db-snapshot-completed --db-snapshot-identifier "$snapshot_id"
    echo "Snapshot ready: $snapshot_id"
    ;;

  list)
    aws rds describe-db-snapshots \
      --db-instance-identifier "$db_id" \
      --query 'DBSnapshots[].{Id:DBSnapshotIdentifier,Created:SnapshotCreateTime,Status:Status,Type:SnapshotType}' \
      --output table
    ;;

  restore-to-point-in-time)
    [ $# -ge 4 ] || usage
    target_time=$3
    new_id=$4
    echo "Restoring $db_id to $target_time as new instance $new_id"
    aws rds restore-db-instance-to-point-in-time \
      --source-db-instance-identifier "$db_id" \
      --target-db-instance-identifier "$new_id" \
      --restore-time "$target_time" \
      --no-publicly-accessible
    echo "Restore initiated. New instance: $new_id (still needs its own subnet group / security group applied if restoring across environments)."
    ;;

  *)
    usage
    ;;
esac
