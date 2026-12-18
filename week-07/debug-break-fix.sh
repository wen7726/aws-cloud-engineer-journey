#!/usr/bin/env bash
# Debug Lab 7.3: scope the Lambda policy to the wrong table, observe 500 + CloudWatch error, then restore.
set -uo pipefail
cd "$(dirname "$0")"; export AWS_REGION="${AWS_REGION:-us-east-1}"
API_ID=$(python3 -c 'import json;print(json.load(open(".lab-state.json"))["api_id"])')
URL="https://$API_ID.execute-api.$AWS_REGION.amazonaws.com/properties/R100001"
ROLE=training-w7-get-property-role; ACCT=$(aws sts get-caller-identity --query Account --output text)
setpol() { aws iam put-role-policy --role-name $ROLE --policy-name GetItemPropertiesOnly --policy-document "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"dynamodb:GetItem\"],\"Resource\":\"arn:aws:dynamodb:$AWS_REGION:$ACCT:table/$1\"}]}"; }
# Warm Lambda containers cache role credentials, so force a fresh execution environment after each policy change.
cold() { aws lambda update-function-configuration --function-name get-property --environment "Variables={TABLE_NAME=Properties,COLD=$(date +%s)}" >/dev/null; aws lambda wait function-updated-v2 --function-name get-property; }
{
echo "# BREAK: policy scoped to table 'Property' (typo)"; setpol Property; sleep 15; cold
curl -s -w '\nHTTP %{http_code}\n' "$URL"
sleep 10; echo "# CloudWatch error (account id masked)"
aws logs filter-log-events --log-group-name /aws/lambda/get-property --filter-pattern AccessDenied \
  --start-time $(( ($(date +%s) - 300) * 1000 )) --query 'events[0].message' --output text | sed "s/$ACCT/<account-id>/g" | head -c 700; echo
echo "# FIX: restore policy to 'Properties'"; setpol Properties; sleep 15; cold
curl -s -w '\nHTTP %{http_code}\n' "$URL"
} | tee evidence/debug-7.3.txt
