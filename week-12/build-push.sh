#!/usr/bin/env bash
# Step 1: create only the ECR repository, then build and push the image (Docker Desktop must be running).
# The ECS service cannot start until the image exists, so the full apply comes afterwards.
set -euo pipefail
source "$(dirname "$0")/common.sh"
terraform init
terraform apply -target=aws_ecr_repository.app -auto-approve
ACCT=$(aws sts get-caller-identity --query Account --output text)
REGISTRY="$ACCT.dkr.ecr.us-east-1.amazonaws.com"
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin "$REGISTRY"
docker build -t property-api app
docker tag property-api:latest "$REGISTRY/property-api:latest"
docker push "$REGISTRY/property-api:latest"
echo "Image pushed. Next: terraform plan -out=tfplan, review it, then terraform apply tfplan"
