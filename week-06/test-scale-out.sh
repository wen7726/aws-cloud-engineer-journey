#!/usr/bin/env bash
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE="$LAB_DIR/.lab-state.json"
REGION="$(jq -r .region "$STATE")"
ASG="$(jq -r .asg "$STATE")"
mkdir -p "$LAB_DIR/evidence/runtime"

INSTANCE_IDS="$(aws autoscaling describe-auto-scaling-groups --region "$REGION" --auto-scaling-group-names "$ASG" --query 'AutoScalingGroups[0].Instances[?LifecycleState==`InService`].InstanceId' --output text)"
for _ in $(seq 1 20); do
  ONLINE="$(aws ssm describe-instance-information --region "$REGION" --filters Key=InstanceIds,Values=$(echo "$INSTANCE_IDS" | tr '\t' ',') --query 'length(InstanceInformationList)' --output text)"
  [[ "$ONLINE" -ge 2 ]] && break
  sleep 15
done
[[ "$ONLINE" -ge 2 ]]

START="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
COMMAND_ID="$(aws ssm send-command --region "$REGION" --instance-ids $INSTANCE_IDS --document-name AWS-RunShellScript --parameters 'commands=["for i in 1 2; do timeout 420 sha256sum /dev/zero >/dev/null & done"]' --query Command.CommandId --output text)"

SCALED=""
for _ in $(seq 1 35); do
  DESIRED="$(aws autoscaling describe-auto-scaling-groups --region "$REGION" --auto-scaling-group-names "$ASG" --query 'AutoScalingGroups[0].DesiredCapacity' --output text)"
  if [[ "$DESIRED" -gt 2 ]]; then SCALED="$DESIRED"; break; fi
  sleep 20
done
END="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
[[ -n "$SCALED" ]]
aws autoscaling describe-scaling-activities --region "$REGION" --auto-scaling-group-name "$ASG" --max-items 20 --output json > "$LAB_DIR/evidence/runtime/scale-out-activities.json"
aws cloudwatch get-metric-data --region "$REGION" --start-time "$(date -u -v-15M +%Y-%m-%dT%H:%M:%SZ)" --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --metric-data-queries "Id=cpu,MetricStat={Metric={Namespace=AWS/EC2,MetricName=CPUUtilization,Dimensions=[{Name=AutoScalingGroupName,Value=$ASG}]},Period=60,Stat=Average},ReturnData=true" --output json > "$LAB_DIR/evidence/runtime/cpu-metrics.json"
printf 'scale-out: PASS\ncommand: %s\ninitial desired: 2\nscaled desired: %s\nstarted: %s\nobserved: %s\n' "$COMMAND_ID" "$SCALED" "$START" "$END" | tee "$LAB_DIR/evidence/runtime/scale-out.txt"
