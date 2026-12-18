#!/usr/bin/env bash
# Backup and restore drill on DynamoDB: back up, delete a row, restore to a new table, recover the row. Times each step.
set -uo pipefail
source "$(dirname "$0")/common.sh"; mkdir -p evidence
TABLE=Properties; RESTORED=Properties-restored; BK="capstone-drill-$(date +%s)"; KEY='{"L_ListingID":{"S":"R100001"}}'
now() { date +%s; }
{
echo "# Backup/restore drill $(date -u +'%Y-%m-%d %H:%M:%S UTC')"
echo "## Before: $(aws dynamodb get-item --table-name $TABLE --key "$KEY" --query 'Item.L_City.S' --output text)"
T0=$(now)
ARN=$(aws dynamodb create-backup --table-name $TABLE --backup-name "$BK" --query BackupDetails.BackupArn --output text)
until [ "$(aws dynamodb describe-backup --backup-arn "$ARN" --query BackupDescription.BackupDetails.BackupStatus --output text)" = "AVAILABLE" ]; do sleep 3; done
T1=$(now); echo "## Backup available after $((T1-T0)) seconds"
aws dynamodb delete-item --table-name $TABLE --key "$KEY"
echo "## After deleting the row: $(aws dynamodb get-item --table-name $TABLE --key "$KEY" --query 'Item.L_City.S' --output text)"
T2=$(now)
aws dynamodb restore-table-from-backup --target-table-name $RESTORED --backup-arn "$ARN" >/dev/null
until [ "$(aws dynamodb describe-table --table-name $RESTORED --query Table.TableStatus --output text 2>/dev/null)" = "ACTIVE" ]; do sleep 5; done
T3=$(now); echo "## Restored table ACTIVE after $((T3-T2)) seconds"
ITEM=$(aws dynamodb get-item --table-name $RESTORED --key "$KEY" --query Item --output json)
echo "## Row found in restored table: $(echo "$ITEM" | python3 -c 'import sys,json;d=json.load(sys.stdin);print(d["L_City"]["S"] if d else "NO")')"
aws dynamodb put-item --table-name $TABLE --item "$ITEM"
T4=$(now)
echo "## After copying the row back: $(aws dynamodb get-item --table-name $TABLE --key "$KEY" --query 'Item.L_City.S' --output text)"
echo "## Total time from deleting the row to having it back: $((T4-T2)) seconds"
aws dynamodb delete-table --table-name $RESTORED >/dev/null
aws dynamodb delete-backup --backup-arn "$ARN" >/dev/null
echo "## Cleaned up the restored table and the backup"
} 2>&1 | tee evidence/backup-restore-drill.txt
