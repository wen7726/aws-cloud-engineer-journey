#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE_FILE="$LAB_DIR/.lab-state.json"
KEY_FILE="${KEY_FILE:-$HOME/.ssh/training-key.pem}"
KNOWN_HOSTS="$LAB_DIR/evidence/runtime/known_hosts"

REGION="$(jq -r .region "$STATE_FILE")"
VPC_ID="$(jq -r .vpc "$STATE_FILE")"
BASTION_IP="$(jq -r .bastion_public_ip "$STATE_FILE")"
PRIVATE_IP="$(jq -r .private_ip "$STATE_FILE")"

clear
echo "WEEK 5 - VPC AND BASTION VERIFICATION"
echo "======================================"
aws ec2 describe-vpcs --region "$REGION" --vpc-ids "$VPC_ID" --query 'Vpcs[0].{Name:Tags[?Key==`Name`]|[0].Value,CIDR:CidrBlock,State:State}' --output table
aws ec2 describe-subnets --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" --query 'sort_by(Subnets,&CidrBlock)[].{Name:Tags[?Key==`Name`]|[0].Value,CIDR:CidrBlock,AZ:AvailabilityZone}' --output table
echo "Testing private host through bastion and NAT..."
PROXY_COMMAND="ssh -o LogLevel=ERROR -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$KNOWN_HOSTS -i $KEY_FILE -W %h:%p ec2-user@$BASTION_IP"
ssh -o LogLevel=ERROR -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$KNOWN_HOSTS" -o ConnectTimeout=15 -i "$KEY_FILE" -o "ProxyCommand=$PROXY_COMMAND" ec2-user@"$PRIVATE_IP" 'printf "private-via-bastion: PASS\n"; printf "private-internet-via-nat: "; curl -fsS --max-time 15 https://checkip.amazonaws.com >/dev/null && echo PASS'
echo "Week 5 verification: PASS"
