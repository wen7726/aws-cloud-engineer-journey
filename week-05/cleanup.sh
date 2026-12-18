#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE_FILE="$LAB_DIR/.lab-state.json"
[[ -f "$STATE_FILE" ]] || { echo "No Week 5 state file; nothing to clean."; exit 0; }

REGION="$(jq -r .region "$STATE_FILE")"
VPC_ID="$(jq -r .vpc "$STATE_FILE")"
mapfile_compat() { while IFS= read -r line; do [[ -n "$line" ]] && printf '%s\n' "$line"; done; }

INSTANCE_IDS="$(jq -r '[.bastion_instance,.private_instance] | map(select(. != null)) | .[]' "$STATE_FILE" | tr '\n' ' ')"
if [[ -n "$INSTANCE_IDS" ]]; then
  aws ec2 terminate-instances --region "$REGION" --instance-ids $INSTANCE_IDS >/dev/null
  aws ec2 wait instance-terminated --region "$REGION" --instance-ids $INSTANCE_IDS
fi

NAT_ID="$(jq -r .nat_gateway "$STATE_FILE")"
aws ec2 delete-nat-gateway --region "$REGION" --nat-gateway-id "$NAT_ID" >/dev/null || true
aws ec2 wait nat-gateway-deleted --region "$REGION" --nat-gateway-ids "$NAT_ID" || true

for SG in "$(jq -r .private_sg "$STATE_FILE")" "$(jq -r .bastion_sg "$STATE_FILE")"; do
  aws ec2 delete-security-group --region "$REGION" --group-id "$SG" 2>/dev/null || true
done

for RT in "$(jq -r .private_route_table "$STATE_FILE")" "$(jq -r .public_route_table "$STATE_FILE")"; do
  for ASSOC in $(aws ec2 describe-route-tables --region "$REGION" --route-table-ids "$RT" --query 'RouteTables[0].Associations[?Main==`false`].RouteTableAssociationId' --output text 2>/dev/null); do
    aws ec2 disassociate-route-table --region "$REGION" --association-id "$ASSOC" >/dev/null || true
  done
  aws ec2 delete-route-table --region "$REGION" --route-table-id "$RT" 2>/dev/null || true
done

for SUBNET in $(jq -r '.public_subnets[],.private_subnets[]' "$STATE_FILE"); do
  aws ec2 delete-subnet --region "$REGION" --subnet-id "$SUBNET" 2>/dev/null || true
done

IGW_ID="$(jq -r .igw "$STATE_FILE")"
aws ec2 detach-internet-gateway --region "$REGION" --internet-gateway-id "$IGW_ID" --vpc-id "$VPC_ID" 2>/dev/null || true
aws ec2 delete-internet-gateway --region "$REGION" --internet-gateway-id "$IGW_ID" 2>/dev/null || true
aws ec2 release-address --region "$REGION" --allocation-id "$(jq -r .eip_allocation "$STATE_FILE")" 2>/dev/null || true
aws ec2 delete-vpc --region "$REGION" --vpc-id "$VPC_ID"

rm "$STATE_FILE"
echo "Week 5 AWS resources deleted."
