#!/usr/bin/env bash
# DR drill: stop every task in one AZ and measure what the service does. Needs the stack running with 2 tasks.
set -uo pipefail
source "$(dirname "$0")/common.sh"; mkdir -p evidence
CLUSTER=capstone-cluster; SERVICE=property-api-service; TABLE=Properties
ALB=$(terraform output -raw alb_dns); TG=$(terraform output -raw target_group_arn)
{
echo "# DR drill $(date -u +'%Y-%m-%d %H:%M:%S UTC')"
TASKS=$(aws ecs list-tasks --cluster $CLUSTER --service-name $SERVICE --query 'taskArns' --output text)
AZ=$(aws ecs describe-tasks --cluster $CLUSTER --tasks $TASKS --query 'tasks[0].availabilityZone' --output text)
VICTIMS=$(aws ecs describe-tasks --cluster $CLUSTER --tasks $TASKS --query "tasks[?availabilityZone=='$AZ'].taskArn" --output text)
echo "Simulated failure: stopping all tasks in $AZ"
MARKER="dr-marker-$(date +%s)"
aws dynamodb put-item --table-name $TABLE --item "{\"L_ListingID\":{\"S\":\"$MARKER\"}}"
echo "Wrote marker item $MARKER just before the failure (to check data loss)"
START=$(date +%s); DIP=0; RTO=""; BAD=0; TOTAL=0
for V in $VICTIMS; do aws ecs stop-task --cluster $CLUSTER --task "$V" --reason "DR drill" >/dev/null; done
for i in $(seq 1 120); do
  CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 "http://$ALB/health")
  RUN=$(aws ecs describe-services --cluster $CLUSTER --services $SERVICE --query 'services[0].runningCount' --output text)
  HEALTHY=$(aws elbv2 describe-target-health --target-group-arn "$TG" --query "length(TargetHealthDescriptions[?TargetHealth.State=='healthy'])" --output text)
  EL=$(( $(date +%s) - START )); TOTAL=$((TOTAL+1)); [ "$CODE" != "200" ] && BAD=$((BAD+1))
  echo "+${EL}s http=$CODE running=$RUN healthy_targets=$HEALTHY"
  { [ "$RUN" != "2" ] || [ "$HEALTHY" != "2" ]; } && DIP=1
  if [ "$DIP" = "1" ] && [ "$RUN" = "2" ] && [ "$HEALTHY" = "2" ]; then RTO=$EL; break; fi
  sleep 3
done
echo "## RTO (stop to 2 running and 2 healthy targets): ${RTO:-not recovered within the window} seconds"
echo "## Probes during the drill: $TOTAL, non-200 responses: $BAD"
FOUND=$(aws dynamodb get-item --table-name $TABLE --key "{\"L_ListingID\":{\"S\":\"$MARKER\"}}" --query 'Item.L_ListingID.S' --output text)
echo "## RPO check: marker written just before the failure is ${FOUND/None/MISSING} afterwards"
aws dynamodb delete-item --table-name $TABLE --key "{\"L_ListingID\":{\"S\":\"$MARKER\"}}"
} 2>&1 | tee evidence/dr-drill.txt
