#!/usr/bin/env bash
# Destroys the whole capstone stack and verifies nothing billable is left.
set -uo pipefail
source "$(dirname "$0")/common.sh"
aws dynamodb delete-table --table-name Properties-restored >/dev/null 2>&1
for B in $(aws dynamodb list-backups --table-name Properties --query 'BackupSummaries[].BackupArn' --output text 2>/dev/null); do aws dynamodb delete-backup --backup-arn "$B" >/dev/null; done
terraform destroy
echo "--- verify (all should be empty)"
aws ec2 describe-nat-gateways --filter Name=state,Values=available --query 'NatGateways[].NatGatewayId'
aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName'
aws ecs list-clusters --query 'clusterArns'
aws ecr describe-repositories --query 'repositories[].repositoryName' 2>&1 | head -3
aws dynamodb list-tables --query 'TableNames'
aws secretsmanager list-secrets --query "SecretList[?starts_with(Name,'property-api')].Name"
aws ec2 describe-addresses --query 'Addresses[].PublicIp'
aws iam list-open-id-connect-providers --query 'OpenIDConnectProviderList[].Arn' | sed -E 's/[0-9]{12}/<account-id>/g'
