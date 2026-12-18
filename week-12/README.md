# Week 12 - Capstone: PropertyLite in Production

## Status

Code written, **not yet deployed or verified**. Nothing below is claimed as a result until `evidence/` holds the real output.

## What is defined (all in Terraform, `main.tf`)

- Network: VPC with 2 public and 2 private subnets and one NAT Gateway.
- Compute: PropertyLite container on ECS Fargate (ARM64, 2 tasks in private subnets) behind an ALB. The ALB accepts HTTP only from my IP.
- Data: the app reads the `Properties` DynamoDB table (synthetic records). This is the one required code change: `week-12/app/app.py` queries DynamoDB instead of the CSV file. The original `propertylite/` is left untouched.
- Delivery: a GitHub Actions workflow with an OIDC role scoped to this repository's `main` branch. See "CI/CD note".
- Observability: dashboard, CPU alarm, unhealthy-host alarm and an SNS email topic.

## Local verification

`app/test_app.py` has 5 unit tests with a mocked DynamoDB table (health, found, missing, city filter, errors not exposed). All 5 passed on 2026-12-18 with Flask 3.0.3 and boto3 1.38.16: `python3 -m unittest -v test_app.py` from `week-12/app`. These tests are not evidence of an AWS deployment.

## Depth items (3 chosen)

1. **Secrets Management.** The task definition pulls a secret from Secrets Manager at start (`secrets`, by ARN); no secret value appears in the task definition or the image. The execution role can read only that one secret. Note: there is no RDS database in this design, so the secret holds an application token instead of an RDS master password.
2. **Disaster-recovery runbook.** `dr-drill.sh` stops all tasks in one AZ and records recovery time, the failed requests during the outage, and whether a marker row written just before the failure survived.
3. **Backup and restore drill.** `backup-restore-drill.sh` backs up the DynamoDB table, deletes a row, restores the backup to a new table, copies the row back and times each step. This is the DynamoDB equivalent of the handbook's RDS snapshot drill and is a deviation from it.

Measured results, the DR runbook and the restore timings will be added here from the real outputs.

## Deploy

```bash
export ALERT_EMAIL=you@example.com
./build-push.sh                       # ECR repo, build and push the image
terraform plan -out=tfplan            # review before applying
terraform apply tfplan
./verify.sh
./dr-drill.sh
./backup-restore-drill.sh
./cleanup.sh                          # terraform destroy plus verification queries
```

Confirm the SNS subscription email after `apply`. Estimated cost while running: about $0.10 per hour (NAT Gateway, ALB, two small Fargate tasks, public IPv4 addresses).

## CI/CD note

The workflow is in `week-12/.github/workflows/deploy.yml`. GitHub only runs workflows from the repository root, so copy it to `.github/workflows/` to activate it, set the repository variable `AWS_ROLE_ARN` to the `deploy_role_arn` output, and push to `main`. It is not at the root yet because it would fail until the stack exists. The Terraform here creates the GitHub OIDC provider; do not also run `week-10/setup-oidc.sh`, because an account can have only one provider for that URL.

## Final checklist

- [x] Terraform code that defines the environment
- [x] Architecture diagram (`ARCHITECTURE.md`, Mermaid)
- [x] Setup and teardown instructions (this README)
- [ ] Deployed and verified (`evidence/verify.txt`)
- [ ] CloudWatch dashboard and alarm screenshot
- [ ] Write-up of depth items with measurements
- [ ] Recorded walkthrough (to be recorded by me; link goes here)
- [ ] Practice exam scores and weak-domain notes (to be done by me)
