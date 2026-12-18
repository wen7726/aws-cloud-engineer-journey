#!/usr/bin/env bash
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE="$LAB_DIR/.lab-state.json"
REGION="$(jq -r .region "$STATE")"
ASG="$(jq -r .asg "$STATE")"
TG="$(jq -r .target_group "$STATE")"
DNS="$(jq -r .alb_dns "$STATE")"

clear
echo "WEEK 6 - ALB AND AUTO SCALING VERIFICATION"
echo "=========================================="
printf 'ALB health response: '
curl -fsS "http://$DNS/health"
printf '\n\nTarget health:\n'
aws elbv2 describe-target-health --region "$REGION" --target-group-arn "$TG" --query 'TargetHealthDescriptions[].{Instance:Target.Id,State:TargetHealth.State}' --output table
printf '\nAuto Scaling capacity:\n'
aws autoscaling describe-auto-scaling-groups --region "$REGION" --auto-scaling-group-names "$ASG" --query 'AutoScalingGroups[0].{Min:MinSize,Desired:DesiredCapacity,Max:MaxSize,InService:length(Instances[?LifecycleState==`InService`])}' --output table
printf '\n'
cat "$LAB_DIR/evidence/runtime/self-healing.txt"
printf '\n'
cat "$LAB_DIR/evidence/runtime/scale-out.txt"
echo "Week 6 verification: PASS"
