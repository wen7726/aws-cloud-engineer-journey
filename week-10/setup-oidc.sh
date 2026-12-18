#!/usr/bin/env bash
# Creates the GitHub OIDC provider and a least-privilege deploy role. This CHANGES IAM: review before running.
set -euo pipefail
cd "$(dirname "$0")"
GH_REPO="${GH_REPO:-wen7726/aws-cloud-engineer-journey}"
ACCT=$(aws sts get-caller-identity --query Account --output text)
ROLE=github-actions-deploy-role
OIDC_ARN="arn:aws:iam::$ACCT:oidc-provider/token.actions.githubusercontent.com"

aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$OIDC_ARN" >/dev/null 2>&1 || \
  aws iam create-open-id-connect-provider --url https://token.actions.githubusercontent.com \
    --client-id-list sts.amazonaws.com --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1 >/dev/null

# Only workflows on the main branch of this one repository can assume the role.
cat > /tmp/w10-trust.json <<JSON
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Federated":"$OIDC_ARN"},
 "Action":"sts:AssumeRoleWithWebIdentity",
 "Condition":{"StringEquals":{"token.actions.githubusercontent.com:aud":"sts.amazonaws.com",
 "token.actions.githubusercontent.com:sub":"repo:$GH_REPO:ref:refs/heads/main"}}}]}
JSON

# Least privilege: push to one ECR repository and update one ECS service.
cat > /tmp/w10-policy.json <<JSON
{"Version":"2012-10-17","Statement":[
 {"Effect":"Allow","Action":"ecr:GetAuthorizationToken","Resource":"*"},
 {"Effect":"Allow","Action":["ecr:BatchCheckLayerAvailability","ecr:InitiateLayerUpload","ecr:UploadLayerPart","ecr:CompleteLayerUpload","ecr:PutImage","ecr:BatchGetImage","ecr:GetDownloadUrlForLayer"],
  "Resource":"arn:aws:ecr:us-east-1:$ACCT:repository/property-api"},
 {"Effect":"Allow","Action":["ecs:UpdateService","ecs:DescribeServices"],
  "Resource":"arn:aws:ecs:us-east-1:$ACCT:service/training-cluster/property-api-service"}]}
JSON

aws iam get-role --role-name $ROLE >/dev/null 2>&1 || \
  aws iam create-role --role-name $ROLE --assume-role-policy-document file:///tmp/w10-trust.json >/dev/null
aws iam put-role-policy --role-name $ROLE --policy-name DeployPropertyLite --policy-document file:///tmp/w10-policy.json
echo "Role ARN (store it as the GitHub repository variable AWS_ROLE_ARN):"
aws iam get-role --role-name $ROLE --query Role.Arn --output text
