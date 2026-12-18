#!/usr/bin/env bash
# Week 11 via the CLI only: dashboard and CPU alarm for the running capstone service.
# Reuses the SNS topic that Terraform created (and its confirmed email subscription).
set -euo pipefail
cd "$(dirname "$0")"
export AWS_REGION=us-east-1
TOPIC_ARN=$(terraform -chdir=../week-12 output -raw sns_topic_arn)
aws cloudwatch put-dashboard --dashboard-name training-dashboard --dashboard-body file://dashboard.json
aws cloudwatch put-metric-alarm --alarm-name high-cpu-property-api \
  --namespace AWS/ECS --metric-name CPUUtilization \
  --dimensions Name=ServiceName,Value=property-api-service Name=ClusterName,Value=capstone-cluster \
  --statistic Average --period 60 --evaluation-periods 2 --threshold 70 \
  --comparison-operator GreaterThanThreshold --alarm-actions "$TOPIC_ARN"
mkdir -p evidence
{ echo "# $(date -u +'%Y-%m-%d %H:%M:%S UTC')"
  aws cloudwatch describe-alarms --alarm-names high-cpu-property-api --query 'MetricAlarms[].{Alarm:AlarmName,State:StateValue,Threshold:Threshold}'
  aws cloudwatch list-dashboards --dashboard-name-prefix training-dashboard --query 'DashboardEntries[].DashboardName'
} | tee evidence/monitoring.txt
