#!/usr/bin/env bash
# Removes the deploy role and the GitHub OIDC provider created by setup-oidc.sh.
set -uo pipefail
ACCT=$(aws sts get-caller-identity --query Account --output text)
aws iam delete-role-policy --role-name github-actions-deploy-role --policy-name DeployPropertyLite
aws iam delete-role --role-name github-actions-deploy-role
aws iam delete-open-id-connect-provider --open-id-connect-provider-arn "arn:aws:iam::$ACCT:oidc-provider/token.actions.githubusercontent.com"
aws iam get-role --role-name github-actions-deploy-role 2>&1 | head -2
