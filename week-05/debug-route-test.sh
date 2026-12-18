#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE_FILE="$LAB_DIR/.lab-state.json"
KEY_FILE="${KEY_FILE:-$HOME/.ssh/training-key.pem}"
EVIDENCE_DIR="$LAB_DIR/evidence/runtime"
KNOWN_HOSTS="$EVIDENCE_DIR/known_hosts"

REGION="$(jq -r .region "$STATE_FILE")"
PRIVATE_SUBNET="$(jq -r '.private_subnets[0]' "$STATE_FILE")"
PRIVATE_RT="$(jq -r .private_route_table "$STATE_FILE")"
BASTION_IP="$(jq -r .bastion_public_ip "$STATE_FILE")"
PRIVATE_IP="$(jq -r .private_ip "$STATE_FILE")"

ASSOC_ID="$(aws ec2 describe-route-tables --region "$REGION" --route-table-ids "$PRIVATE_RT" --query "RouteTables[0].Associations[?SubnetId=='$PRIVATE_SUBNET'].RouteTableAssociationId | [0]" --output text)"
[[ "$ASSOC_ID" != "None" ]] || { echo "Private subnet association not found" >&2; exit 1; }

restore_route() {
  aws ec2 associate-route-table --region "$REGION" --route-table-id "$PRIVATE_RT" --subnet-id "$PRIVATE_SUBNET" >/dev/null
}
trap restore_route EXIT

aws ec2 disassociate-route-table --region "$REGION" --association-id "$ASSOC_ID" >/dev/null
sleep 3

PROXY_COMMAND="ssh -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$KNOWN_HOSTS -i $KEY_FILE -W %h:%p ec2-user@$BASTION_IP"
set +e
ssh -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$KNOWN_HOSTS" -o ConnectTimeout=15 -i "$KEY_FILE" -o "ProxyCommand=$PROXY_COMMAND" ec2-user@"$PRIVATE_IP" 'curl -fsS --max-time 5 https://checkip.amazonaws.com' > "$EVIDENCE_DIR/debug-no-nat.txt" 2>&1
DEBUG_RC=$?
set -e

if [[ "$DEBUG_RC" -eq 0 ]]; then
  echo "Expected the internet request to fail, but it succeeded." >&2
  exit 1
fi
echo "Expected failure reproduced (curl exit $DEBUG_RC)." | tee -a "$EVIDENCE_DIR/debug-no-nat.txt"

restore_route
trap - EXIT
sleep 3
ssh -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$KNOWN_HOSTS" -o ConnectTimeout=15 -i "$KEY_FILE" -o "ProxyCommand=$PROXY_COMMAND" ec2-user@"$PRIVATE_IP" 'curl -fsS --max-time 15 https://checkip.amazonaws.com' | tee "$EVIDENCE_DIR/debug-route-restored.txt"
echo "Private route-table association restored and verified."
