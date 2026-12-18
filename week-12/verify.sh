#!/usr/bin/env bash
# Waits for healthy targets, then exercises the API through the ALB. Saves real output to evidence/.
set -uo pipefail
source "$(dirname "$0")/common.sh"; mkdir -p evidence
ALB=$(terraform output -raw alb_dns); TG=$(terraform output -raw target_group_arn)
{
echo "# $(date -u +'%Y-%m-%d %H:%M:%S UTC')"
for i in $(seq 1 40); do
  H=$(aws elbv2 describe-target-health --target-group-arn "$TG" --query "length(TargetHealthDescriptions[?TargetHealth.State=='healthy'])" --output text)
  [ "$H" = "2" ] && break; echo "waiting for targets ($i/40) healthy=$H"; sleep 10
done
echo "## healthy targets: $H"
echo "## GET /health";             curl -s --max-time 10 "http://$ALB/health"; echo
echo "## GET /properties/R100001"; curl -s --max-time 10 "http://$ALB/properties/R100001"; echo
echo "## GET /properties?city=san%20jose"; curl -s --max-time 10 "http://$ALB/properties?city=san%20jose"; echo
echo "## secret handling: the task definition references the secret by ARN only"
aws ecs describe-task-definition --task-definition property-api-capstone \
  --query 'taskDefinition.containerDefinitions[0].{secrets:secrets,plaintextEnvNames:environment[].name}' | sed -E 's/[0-9]{12}/<account-id>/g'
} 2>&1 | tee evidence/verify.txt
