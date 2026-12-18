#!/usr/bin/env bash
# Create the ECR repo if needed, build the PropertyLite image and push it. Requires Docker Desktop running.
set -euo pipefail
cd "$(dirname "$0")/../propertylite"
REGION=us-east-1
ACCT=$(aws sts get-caller-identity --query Account --output text)
REGISTRY="$ACCT.dkr.ecr.$REGION.amazonaws.com"
aws ecr describe-repositories --repository-names property-api >/dev/null 2>&1 || \
  aws ecr create-repository --repository-name property-api --image-scanning-configuration scanOnPush=true >/dev/null
aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin "$REGISTRY"
docker build -t property-api .
docker tag property-api:latest "$REGISTRY/property-api:latest"
docker push "$REGISTRY/property-api:latest"
aws ecr describe-images --repository-name property-api --query 'imageDetails[].{tags:imageTags,sizeBytes:imageSizeInBytes}'
