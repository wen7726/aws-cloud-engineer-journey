#!/usr/bin/env bash
# Week 7: DynamoDB -> Lambda -> HTTP API, plus SQS with DLQ. Synthetic data only.
set -euo pipefail
cd "$(dirname "$0")"
export AWS_REGION="${AWS_REGION:-us-east-1}" AWS_DEFAULT_REGION="${AWS_REGION:-us-east-1}"
TABLE=Properties; ROLE=training-w7-get-property-role; FN=get-property
ACCT=$(aws sts get-caller-identity --query Account --output text)
TABLE_ARN="arn:aws:dynamodb:$AWS_REGION:$ACCT:table/$TABLE"

echo "== DynamoDB table"
if ! aws dynamodb describe-table --table-name $TABLE >/dev/null 2>&1; then
  aws dynamodb create-table --table-name $TABLE \
    --attribute-definitions AttributeName=L_ListingID,AttributeType=S \
    --key-schema AttributeName=L_ListingID,KeyType=HASH --billing-mode PAY_PER_REQUEST >/dev/null
  aws dynamodb wait table-exists --table-name $TABLE
fi
put() { aws dynamodb put-item --table-name $TABLE --item "{\"L_ListingID\":{\"S\":\"$1\"},\"L_City\":{\"S\":\"$2\"},\"L_Keyword2\":{\"N\":\"$3\"},\"L_SystemPrice\":{\"N\":\"$4\"}}"; }
put R100001 Sacramento 3 450000; put R100002 Sacramento 2 550000
put R100003 "San Jose" 4 1400000; put R100004 "San Jose" 3 1300000; put R100005 "San Diego" 3 850000

echo "== IAM role (logs + GetItem on this one table only)"
cat > /tmp/w7-trust.json <<JSON
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"lambda.amazonaws.com"},"Action":"sts:AssumeRole"}]}
JSON
cat > policy-dynamodb-getitem.json <<JSON
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["dynamodb:GetItem"],"Resource":"$TABLE_ARN"}]}
JSON
aws iam get-role --role-name $ROLE >/dev/null 2>&1 || aws iam create-role --role-name $ROLE --assume-role-policy-document file:///tmp/w7-trust.json >/dev/null
aws iam attach-role-policy --role-name $ROLE --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam put-role-policy --role-name $ROLE --policy-name GetItemPropertiesOnly --policy-document file://policy-dynamodb-getitem.json
sleep 12

echo "== Lambda"
rm -f /tmp/w7-handler.zip; zip -j -q /tmp/w7-handler.zip handler.py
ROLE_ARN=$(aws iam get-role --role-name $ROLE --query Role.Arn --output text)
if aws lambda get-function --function-name $FN >/dev/null 2>&1; then
  aws lambda update-function-code --function-name $FN --zip-file fileb:///tmp/w7-handler.zip >/dev/null
else
  aws lambda create-function --function-name $FN --runtime python3.12 --handler handler.lambda_handler \
    --role "$ROLE_ARN" --zip-file fileb:///tmp/w7-handler.zip --timeout 10 \
    --environment "Variables={TABLE_NAME=$TABLE}" >/dev/null
fi
aws lambda wait function-active-v2 --function-name $FN
FN_ARN=$(aws lambda get-function --function-name $FN --query Configuration.FunctionArn --output text)

echo "== HTTP API"
API_ID=$(aws apigatewayv2 create-api --name training-w7-api --protocol-type HTTP --query ApiId --output text)
INT=$(aws apigatewayv2 create-integration --api-id $API_ID --integration-type AWS_PROXY \
  --integration-uri "$FN_ARN" --payload-format-version 2.0 --query IntegrationId --output text)
aws apigatewayv2 create-route --api-id $API_ID --route-key 'GET /properties/{id}' --target integrations/$INT >/dev/null
aws apigatewayv2 create-stage --api-id $API_ID --stage-name '$default' --auto-deploy >/dev/null
aws lambda add-permission --function-name $FN --statement-id apigw-invoke --action lambda:InvokeFunction \
  --principal apigateway.amazonaws.com --source-arn "arn:aws:execute-api:$AWS_REGION:$ACCT:$API_ID/*/*/properties/{id}" >/dev/null

echo "== SQS + DLQ"
DLQ_URL=$(aws sqs create-queue --queue-name property-dlq --query QueueUrl --output text)
DLQ_ARN=$(aws sqs get-queue-attributes --queue-url "$DLQ_URL" --attribute-names QueueArn --query Attributes.QueueArn --output text)
Q_URL=$(aws sqs create-queue --queue-name property-queue --attributes \
  "{\"RedrivePolicy\":\"{\\\"deadLetterTargetArn\\\":\\\"$DLQ_ARN\\\",\\\"maxReceiveCount\\\":\\\"3\\\"}\"}" --query QueueUrl --output text)

printf '{"api_id":"%s","queue_url":"%s","dlq_url":"%s"}\n' "$API_ID" "$Q_URL" "$DLQ_URL" > .lab-state.json
echo "API: https://$API_ID.execute-api.$AWS_REGION.amazonaws.com"
