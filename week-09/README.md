# Week 9 - Containers and ECS Fargate

## Objective

Package the unmodified PropertyLite app in a container, push it to Amazon ECR and run it on ECS Fargate, with the cluster, task definition and service defined in Terraform.

## Architecture

- `propertylite/Dockerfile`: `python:3.12-slim`, installs Flask, runs `app.py` on port 8080.
- Amazon ECR repository `property-api` (image scanning on push).
- Terraform (`main.tf`): a VPC with two public subnets, an ECS cluster, a CloudWatch log group (1-day retention), a task execution role, a task definition and a Fargate service with 1 task.
- The task has a public IP. Its security group allows port 8080 only from my own IP.

## Decisions and deviations from the handbook

- **ARM64 task:** I build on an Apple Silicon Mac, so the image is arm64. The task definition sets `cpu_architecture = "ARM64"` so it runs without emulation and costs less. An x86 task would fail with an exec format error.
- **No NAT Gateway:** the task is in a public subnet with a public IP so it can pull its image, as the handbook design does. This avoids the hourly NAT cost.
- **Security group:** the handbook example leaves the default security group, which blocks inbound traffic. I added an explicit rule for my IP only.
- **Logging:** I added an `awslogs` configuration so container output is available in CloudWatch for troubleshooting.
- **Image tag:** the handbook commands contain inconsistent repository names (`propertyapi` and `property-api`); I used `property-api` everywhere.

## Reproducible workflow

```bash
./build-push.sh                       # create ECR repo, build, push (Docker Desktop must be running)
terraform init
terraform plan -var "my_ip_cidr=<your-ip>/32" -out=tfplan
terraform apply tfplan
./verify.sh                           # waits for the task, then calls the API
./cleanup.sh                          # terraform destroy, delete the ECR repo
```

## Verification (real output in `evidence/verify.txt`)

- `terraform plan`: 18 to add, 0 to change, 0 to destroy.
- Service `runningCount` = 1 and task status `RUNNING`.
- `GET /health` returned `{"status":"ok"}`.
- `GET /properties/R100234` returned the Sacramento listing.
- `task-definition.json` is the registered task definition (account ID masked).

My first verification attempt found `runningCount` 0 and no response, so I did not record it as a pass. I rebuilt, redeployed and waited for the task to reach `RUNNING` before verifying again. I did not diagnose the cause of the first attempt, because the stack had already been destroyed.

## Security

- Port 8080 is open to my IP only. No credentials are stored in the image or in Terraform.
- The task execution role uses only the AWS-managed `AmazonECSTaskExecutionRolePolicy` (pull image, write logs).
- State files and plan files are not committed because they can contain sensitive values.

## Cleanup

`cleanup.sh` runs `terraform destroy` and deletes the ECR repository with its images.

Teardown status: verified on 2026-12-18 UTC. `terraform destroy` reported 18 resources destroyed and the ECR repository was deleted with `--force`. The follow-up AWS CLI checks returned no ECS clusters, no ECR repositories and no `training-vpc-w9` VPC.
