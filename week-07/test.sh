#!/usr/bin/env bash
# Smoke tests with real output saved to evidence/. No account IDs are written.
set -uo pipefail
cd "$(dirname "$0")"; export AWS_REGION="${AWS_REGION:-us-east-1}"
API_ID=$(python3 -c 'import json;print(json.load(open(".lab-state.json"))["api_id"])')
Q_URL=$(python3 -c 'import json;print(json.load(open(".lab-state.json"))["queue_url"])')
BASE="https://$API_ID.execute-api.$AWS_REGION.amazonaws.com"; mkdir -p evidence
ts() { date -u +"%Y-%m-%d %H:%M:%S UTC"; }
{
echo "# $(ts)"; echo "## existing id"; curl -s -w '\nHTTP %{http_code}\n' "$BASE/properties/R100001"
echo "## missing id";  curl -s -w '\nHTTP %{http_code}\n' "$BASE/properties/NOPE"
} | tee evidence/api-test.txt
{
echo "# $(ts)"; echo "## send"; aws sqs send-message --queue-url "$Q_URL" --message-body '{"PropertyId":"R100001"}' --query MessageId --output text
echo "## receive"; aws sqs receive-message --queue-url "$Q_URL" --wait-time-seconds 5 --query 'Messages[0].Body' --output text
} | tee evidence/sqs-test.txt
