#!/usr/bin/env bash
# Destroy the Terraform stack, then delete the ECR repository (and its images).
set -uo pipefail
cd "$(dirname "$0")"
terraform destroy -var "my_ip_cidr=$(curl -fsS https://checkip.amazonaws.com | tr -d '\n')/32"
aws ecr delete-repository --repository-name property-api --force
echo "--- verify (all should be empty)"
aws ecs list-clusters --query 'clusterArns'
aws ecr describe-repositories --query 'repositories[].repositoryName' 2>&1 | head -3
aws ec2 describe-vpcs --filters Name=tag:Name,Values=training-vpc-w9 --query 'Vpcs[].VpcId'
