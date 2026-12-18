#!/usr/bin/env bash
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE="$LAB_DIR/.lab-state.json"
REGION="$(jq -r .region "$STATE")"
ASG="$(jq -r .asg "$STATE")"
TG="$(jq -r .target_group "$STATE")"
mkdir -p "$LAB_DIR/evidence/runtime"

aws autoscaling update-auto-scaling-group --region "$REGION" --auto-scaling-group-name "$ASG" --min-size 2 --desired-capacity 2
for _ in $(seq 1 30); do
  READY="$(aws autoscaling describe-auto-scaling-groups --region "$REGION" --auto-scaling-group-names "$ASG" --query 'length(AutoScalingGroups[0].Instances[?LifecycleState==`InService`])' --output text)"
  [[ "$READY" == "2" ]] && break
  sleep 10
done
BEFORE_IDS="$(aws autoscaling describe-auto-scaling-groups --region "$REGION" --auto-scaling-group-names "$ASG" --query 'AutoScalingGroups[0].Instances[?LifecycleState==`InService`].InstanceId' --output text)"
BEFORE="$(printf '%s\n' "$BEFORE_IDS" | awk '{print $1}')"
START="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
aws ec2 terminate-instances --region "$REGION" --instance-ids "$BEFORE" >/dev/null

AFTER=""
for _ in $(seq 1 40); do
  CURRENT_IDS="$(aws autoscaling describe-auto-scaling-groups --region "$REGION" --auto-scaling-group-names "$ASG" --query 'AutoScalingGroups[0].Instances[?LifecycleState==`InService`].InstanceId' --output text)"
  AFTER="$(for id in $CURRENT_IDS; do if ! printf '%s\n' "$BEFORE_IDS" | tr '\t' '\n' | grep -qx "$id"; then echo "$id"; break; fi; done)"
  HEALTHY="$(aws elbv2 describe-target-health --region "$REGION" --target-group-arn "$TG" --query 'length(TargetHealthDescriptions[?TargetHealth.State==`healthy`])' --output text)"
  [[ -n "$AFTER" && "$HEALTHY" == "2" ]] && break
  sleep 15
done
END="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
[[ -n "$AFTER" && "$AFTER" != "$BEFORE" ]]
aws autoscaling describe-scaling-activities --region "$REGION" --auto-scaling-group-name "$ASG" --max-items 10 --output json > "$LAB_DIR/evidence/runtime/self-healing-activities.json"
printf 'self-healing: PASS\nterminated: %s\nreplacement: %s\nstarted: %s\nrestored: %s\n' "$BEFORE" "$AFTER" "$START" "$END" | tee "$LAB_DIR/evidence/runtime/self-healing.txt"
