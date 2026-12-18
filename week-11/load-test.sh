#!/usr/bin/env bash
# Sends sustained parallel requests to the ALB for 4 minutes, then reports the alarm state.
# If the alarm stays OK (a 0.25 vCPU task may not reach 70%), it then forces ALARM with set-alarm-state:
# that proves the email path only, and is labelled as such in the output.
set -uo pipefail
cd "$(dirname "$0")"; mkdir -p evidence
export AWS_REGION=us-east-1
ALB=$(terraform -chdir=../week-12 output -raw alb_dns)
{
echo "# $(date -u +'%Y-%m-%d %H:%M:%S UTC') load test against the ALB for 240 seconds"
END=$((SECONDS+240))
while [ $SECONDS -lt $END ]; do seq 1 80 | xargs -P 80 -I{} curl -s -o /dev/null --max-time 5 "http://$ALB/properties"; done
echo "# $(date -u +'%Y-%m-%d %H:%M:%S UTC') load finished; waiting 90 seconds for metrics"; sleep 90
echo "## CPU datapoints (last 10 minutes)"
aws cloudwatch get-metric-statistics --namespace AWS/ECS --metric-name CPUUtilization \
  --dimensions Name=ServiceName,Value=property-api-service Name=ClusterName,Value=capstone-cluster \
  --start-time "$(date -u -v-10M +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '-10 min' +%Y-%m-%dT%H:%M:%SZ)" \
  --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --period 60 --statistics Average Maximum \
  --query 'sort_by(Datapoints,&Timestamp)[].{t:Timestamp,avg:Average,max:Maximum}' --output table
STATE=$(aws cloudwatch describe-alarms --alarm-names high-cpu-property-api --query 'MetricAlarms[0].StateValue' --output text)
echo "## Alarm state after real load: $STATE"
if [ "$STATE" != "ALARM" ]; then
  echo "## CPU did not cross the threshold; forcing ALARM to test notification delivery only (not a real breach)"
  aws cloudwatch set-alarm-state --alarm-name high-cpu-property-api --state-value ALARM --state-reason "Notification test"
fi
} 2>&1 | tee evidence/load-test.txt
