#!/usr/bin/env bash
# Wait for the task to run, then call PropertyLite on its public IP. Saves real output to evidence/.
set -uo pipefail
cd "$(dirname "$0")"; mkdir -p evidence
{
echo "# $(date -u +'%Y-%m-%d %H:%M:%S UTC')"
RUNNING=0
for i in $(seq 1 30); do
  RUNNING=$(aws ecs describe-services --cluster training-cluster --services property-api-service --query 'services[0].runningCount' --output text)
  [ "$RUNNING" = "1" ] && break
  echo "waiting for task ($i/30), runningCount=$RUNNING"; sleep 10
done
echo "## runningCount"; echo "$RUNNING"
if [ "$RUNNING" != "1" ]; then
  echo "## FAILED: task is not running. Diagnostics:"
  STOPPED=$(aws ecs list-tasks --cluster training-cluster --desired-status STOPPED --query 'taskArns[0]' --output text)
  [ "$STOPPED" != "None" ] && aws ecs describe-tasks --cluster training-cluster --tasks "$STOPPED" --query 'tasks[0].{stopCode:stopCode,stoppedReason:stoppedReason,container:containers[0].reason}'
  aws logs tail /ecs/property-api --since 15m 2>&1 | tail -20
  exit 1
fi
TASK_ARN=$(aws ecs list-tasks --cluster training-cluster --query 'taskArns[0]' --output text)
echo "## task status"; aws ecs describe-tasks --cluster training-cluster --tasks "$TASK_ARN" --query 'tasks[0].lastStatus' --output text
ENI=$(aws ecs describe-tasks --cluster training-cluster --tasks "$TASK_ARN" --query "tasks[0].attachments[0].details[?name=='networkInterfaceId'].value" --output text)
IP=$(aws ec2 describe-network-interfaces --network-interface-ids "$ENI" --query 'NetworkInterfaces[0].Association.PublicIp' --output text)
sleep 5
echo "## /health"; curl -s --max-time 10 "http://$IP:8080/health"
echo "## /properties/R100234"; curl -s --max-time 10 "http://$IP:8080/properties/R100234"
} 2>&1 | sed -E 's/[0-9]{12}/<account-id>/g' | tee evidence/verify.txt
aws ecs describe-task-definition --task-definition property-api --query taskDefinition \
  | sed -E 's/[0-9]{12}/<account-id>/g' > task-definition.json
