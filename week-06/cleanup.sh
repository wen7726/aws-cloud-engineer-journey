#!/usr/bin/env bash
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE="$LAB_DIR/.lab-state.json"
[[ -f "$STATE" ]] || { echo "No Week 6 state; nothing to clean."; exit 0; }
R="$(jq -r .region "$STATE")"

ASG="$(jq -r .asg "$STATE")"
aws autoscaling delete-auto-scaling-group --region "$R" --auto-scaling-group-name "$ASG" --force-delete 2>/dev/null || true
for _ in $(seq 1 40); do
  FOUND="$(aws autoscaling describe-auto-scaling-groups --region "$R" --auto-scaling-group-names "$ASG" --query 'length(AutoScalingGroups)' --output text)"
  [[ "$FOUND" == "0" ]] && break
  sleep 10
done
aws ec2 delete-launch-template --region "$R" --launch-template-id "$(jq -r .launch_template "$STATE")" >/dev/null 2>&1 || true
aws elbv2 delete-listener --region "$R" --listener-arn "$(jq -r .listener "$STATE")" 2>/dev/null || true
ALB="$(jq -r .load_balancer "$STATE")"
aws elbv2 delete-load-balancer --region "$R" --load-balancer-arn "$ALB" 2>/dev/null || true
for _ in $(seq 1 30); do
  aws elbv2 describe-load-balancers --region "$R" --load-balancer-arns "$ALB" >/dev/null 2>&1 || break
  sleep 10
done
aws elbv2 delete-target-group --region "$R" --target-group-arn "$(jq -r .target_group "$STATE")" 2>/dev/null || true

PROFILE="$(jq -r .instance_profile "$STATE")"; ROLE="$(jq -r .iam_role "$STATE")"
aws iam remove-role-from-instance-profile --instance-profile-name "$PROFILE" --role-name "$ROLE" 2>/dev/null || true
aws iam delete-instance-profile --instance-profile-name "$PROFILE" 2>/dev/null || true
aws iam detach-role-policy --role-name "$ROLE" --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore 2>/dev/null || true
aws iam delete-role --role-name "$ROLE" 2>/dev/null || true

NAT="$(jq -r .nat "$STATE")"
aws ec2 delete-nat-gateway --region "$R" --nat-gateway-id "$NAT" >/dev/null 2>&1 || true
aws ec2 wait nat-gateway-deleted --region "$R" --nat-gateway-ids "$NAT" || true
for SG in "$(jq -r .app_sg "$STATE")" "$(jq -r .alb_sg "$STATE")"; do aws ec2 delete-security-group --region "$R" --group-id "$SG" 2>/dev/null || true; done
for RT in "$(jq -r .private_rt "$STATE")" "$(jq -r .public_rt "$STATE")"; do
  for A in $(aws ec2 describe-route-tables --region "$R" --route-table-ids "$RT" --query 'RouteTables[0].Associations[?Main==`false`].RouteTableAssociationId' --output text 2>/dev/null); do aws ec2 disassociate-route-table --region "$R" --association-id "$A" >/dev/null || true; done
  aws ec2 delete-route-table --region "$R" --route-table-id "$RT" 2>/dev/null || true
done
for S in $(jq -r '.public_subnets[],.private_subnets[]' "$STATE"); do aws ec2 delete-subnet --region "$R" --subnet-id "$S" 2>/dev/null || true; done
VPC="$(jq -r .vpc "$STATE")"; IGW="$(jq -r .igw "$STATE")"
aws ec2 detach-internet-gateway --region "$R" --internet-gateway-id "$IGW" --vpc-id "$VPC" 2>/dev/null || true
aws ec2 delete-internet-gateway --region "$R" --internet-gateway-id "$IGW" 2>/dev/null || true
aws ec2 release-address --region "$R" --allocation-id "$(jq -r .eip "$STATE")" 2>/dev/null || true
aws ec2 delete-vpc --region "$R" --vpc-id "$VPC"
rm "$STATE"
echo "Week 6 AWS resources deleted."
