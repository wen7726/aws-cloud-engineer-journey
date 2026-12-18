# Week 7 - Serverless and Event-Driven Architecture

## Objectives

Re-host PropertyLite's `GET /properties/{id}` read path serverless, with no always-on compute, and add an SQS queue with a dead-letter queue.

## AWS services used

API Gateway (HTTP API), Lambda (Python 3.12), DynamoDB (on-demand), IAM, SQS, CloudWatch Logs.

## Architecture / request path

```
client --HTTPS--> API Gateway HTTP API --GET /properties/{id}--> Lambda get-property --GetItem--> DynamoDB Properties

property-queue --(maxReceiveCount=3)--> property-dlq
```

- The Lambda execution role has the AWS-managed `AWSLambdaBasicExecutionRole` (CloudWatch Logs) plus an inline policy allowing only `dynamodb:GetItem` on the `Properties` table ARN. See `policy-dynamodb-getitem.json`.
- Only synthetic records are used: R100001 to R100005. No raw MLS data is involved.
- `handler.py` returns 400 for a missing id, 404 for a missing record, and a generic 500 on backend errors. Internal details are logged but never returned to clients.

## Reproducible workflow

```bash
./deploy.sh            # table, role, Lambda, HTTP API, SQS + DLQ
./test.sh              # API and queue smoke tests -> evidence/
./debug-break-fix.sh   # Debug Lab 7.3 -> evidence/debug-7.3.txt
./cleanup.sh           # delete everything
```

## Verification (real results, see `evidence/`)

| Test | Result |
|---|---|
| `GET /properties/R100001` | HTTP 200, same fields as PropertyLite on EC2 |
| `GET /properties/NOPE` | HTTP 404 `{"error": "not found"}` |
| SQS send then receive | The message body was returned |
| Local unit tests | 5 mocked tests pass (`python3 -m unittest -v test_handler.py`); these are not evidence of AWS deployment |

The dead-letter queue is configured with `maxReceiveCount=3`. I did not run a test that drives a message into the DLQ.

## Debug Lab 7.3 - Lambda AccessDenied

1. I changed the inline policy to the wrong table name (`Property` instead of `Properties`).
2. My first attempt still returned HTTP 200. Warm Lambda containers cache the role's temporary credentials, so the policy change had not taken effect.
3. I added a step that updates the function configuration, which forces a fresh execution environment.
4. The second attempt returned HTTP 500 `{"error": "internal server error"}`. CloudWatch Logs showed the failed `get_item` call and matched an `AccessDenied` filter.
5. I restored the policy to `Properties`, forced another fresh environment, and the API returned HTTP 200 again.

Lesson: read the CloudWatch logs first. The API response alone does not show the cause, and IAM changes may not reach warm Lambda containers.

## Evidence

- `evidence/api-test.txt`, `evidence/sqs-test.txt`, `evidence/debug-7.3.txt`: raw outputs captured by the scripts
- `api-test.png`: screenshot of the curl responses
- `debug-7.3.png`: screenshot of the break and fix sequence
- `w7-billing.png`: billing screenshot

## Cost and cleanup

All services used are pay-per-request, so the lab costs only cents. `cleanup.sh` deletes the API, Lambda, log group, IAM role and policies, both queues and the DynamoDB table, then lists what remains.

Teardown status: verified on 2026-12-18 UTC. After `cleanup.sh`, the AWS CLI returned no HTTP APIs, no Lambda functions, no SQS queues and no DynamoDB tables (the table disappeared a few seconds after the first check because deletion is asynchronous). `get-role` for the execution role returned `NoSuchEntity`.
