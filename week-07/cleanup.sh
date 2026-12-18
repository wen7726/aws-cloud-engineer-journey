#!/usr/bin/env bash
# Deletes every Week 7 resource. Run after evidence capture.
set -uo pipefail
cd "$(dirname "$0")"; export AWS_REGION="${AWS_REGION:-us-east-1}"
ROLE=training-w7-get-property-role
[ -f .lab-state.json ] && {
  aws apigatewayv2 delete-api --api-id "$(python3 -c 'import json;print(json.load(open(".lab-state.json"))["api_id"])')"
  aws sqs delete-queue --queue-url "$(python3 -c 'import json;print(json.load(open(".lab-state.json"))["queue_url"])')"
  aws sqs delete-queue --queue-url "$(python3 -c 'import json;print(json.load(open(".lab-state.json"))["dlq_url"])')"
}
aws lambda delete-function --function-name get-property
aws logs delete-log-group --log-group-name /aws/lambda/get-property
aws iam delete-role-policy --role-name $ROLE --policy-name GetItemPropertiesOnly
aws iam detach-role-policy --role-name $ROLE --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam delete-role --role-name $ROLE
aws dynamodb delete-table --table-name Properties >/dev/null
rm -f .lab-state.json
echo "--- verify (all should be empty / not found)"
aws apigatewayv2 get-apis --query 'Items[?Name==`training-w7-api`]'
aws lambda list-functions --query 'Functions[?FunctionName==`get-property`]'
aws sqs list-queues --queue-name-prefix property-
aws dynamodb list-tables
