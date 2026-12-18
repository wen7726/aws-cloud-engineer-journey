#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE_FILE="$LAB_DIR/.lab-state.json"
KEY_FILE="${KEY_FILE:-$HOME/.ssh/training-key.pem}"
EVIDENCE_DIR="$LAB_DIR/evidence/runtime"
mkdir -p "$EVIDENCE_DIR"
KNOWN_HOSTS="$EVIDENCE_DIR/known_hosts"
touch "$KNOWN_HOSTS"

REGION="$(jq -r .region "$STATE_FILE")"
VPC_ID="$(jq -r .vpc "$STATE_FILE")"
BASTION_IP="$(jq -r .bastion_public_ip "$STATE_FILE")"
PRIVATE_IP="$(jq -r .private_ip "$STATE_FILE")"

aws ec2 describe-vpcs --region "$REGION" --vpc-ids "$VPC_ID" --output json > "$EVIDENCE_DIR/vpc.json"
aws ec2 describe-subnets --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" --output json > "$EVIDENCE_DIR/subnets.json"
aws ec2 describe-route-tables --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" --output json > "$EVIDENCE_DIR/route-tables.json"
aws ec2 describe-security-groups --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" --output json > "$EVIDENCE_DIR/security-groups.json"

SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$KNOWN_HOSTS" -o ConnectTimeout=15 -i "$KEY_FILE")
ssh "${SSH_OPTS[@]}" ec2-user@"$BASTION_IP" 'printf "bastion-ok\n"; curl -fsS --max-time 10 https://checkip.amazonaws.com' | tee "$EVIDENCE_DIR/bastion-test.txt"
PROXY_COMMAND="ssh -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$KNOWN_HOSTS -i $KEY_FILE -W %h:%p ec2-user@$BASTION_IP"
ssh "${SSH_OPTS[@]}" -o "ProxyCommand=$PROXY_COMMAND" ec2-user@"$PRIVATE_IP" 'printf "private-via-bastion-ok\n"; curl -fsS --max-time 15 https://checkip.amazonaws.com' | tee "$EVIDENCE_DIR/private-via-bastion-test.txt"

echo "Verification passed. Runtime evidence is under $EVIDENCE_DIR (ignored by Git)."
