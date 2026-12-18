#!/usr/bin/env bash
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
KEY_NAME="${KEY_NAME:-training-key}"
MY_IP="${MY_IP:?Set MY_IP to your public IPv4 address without /32}"
STATE_FILE="$(cd "$(dirname "$0")" && pwd)/.lab-state.json"
NAME_PREFIX="training-w5"

if [[ -f "$STATE_FILE" ]]; then
  echo "State file already exists: $STATE_FILE" >&2
  echo "Run cleanup.sh before deploying another copy." >&2
  exit 1
fi

AZ1="$(aws ec2 describe-availability-zones --region "$REGION" --filters Name=state,Values=available --query 'AvailabilityZones[0].ZoneName' --output text)"
AZ2="$(aws ec2 describe-availability-zones --region "$REGION" --filters Name=state,Values=available --query 'AvailabilityZones[1].ZoneName' --output text)"
AMI_ID="$(aws ssm get-parameter --region "$REGION" --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)"

VPC_ID="$(aws ec2 create-vpc --region "$REGION" --cidr-block 10.0.0.0/16 --tag-specifications "ResourceType=vpc,Tags=[{Key=Name,Value=training-vpc},{Key=Lab,Value=week-05}]" --query 'Vpc.VpcId' --output text)"
aws ec2 modify-vpc-attribute --region "$REGION" --vpc-id "$VPC_ID" --enable-dns-support '{"Value":true}'
aws ec2 modify-vpc-attribute --region "$REGION" --vpc-id "$VPC_ID" --enable-dns-hostnames '{"Value":true}'

PUBLIC_1="$(aws ec2 create-subnet --region "$REGION" --vpc-id "$VPC_ID" --availability-zone "$AZ1" --cidr-block 10.0.1.0/24 --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${NAME_PREFIX}-public-1},{Key=Lab,Value=week-05}]" --query 'Subnet.SubnetId' --output text)"
PUBLIC_2="$(aws ec2 create-subnet --region "$REGION" --vpc-id "$VPC_ID" --availability-zone "$AZ2" --cidr-block 10.0.2.0/24 --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${NAME_PREFIX}-public-2},{Key=Lab,Value=week-05}]" --query 'Subnet.SubnetId' --output text)"
PRIVATE_1="$(aws ec2 create-subnet --region "$REGION" --vpc-id "$VPC_ID" --availability-zone "$AZ1" --cidr-block 10.0.101.0/24 --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${NAME_PREFIX}-private-1},{Key=Lab,Value=week-05}]" --query 'Subnet.SubnetId' --output text)"
PRIVATE_2="$(aws ec2 create-subnet --region "$REGION" --vpc-id "$VPC_ID" --availability-zone "$AZ2" --cidr-block 10.0.102.0/24 --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${NAME_PREFIX}-private-2},{Key=Lab,Value=week-05}]" --query 'Subnet.SubnetId' --output text)"
aws ec2 modify-subnet-attribute --region "$REGION" --subnet-id "$PUBLIC_1" --map-public-ip-on-launch
aws ec2 modify-subnet-attribute --region "$REGION" --subnet-id "$PUBLIC_2" --map-public-ip-on-launch

IGW_ID="$(aws ec2 create-internet-gateway --region "$REGION" --tag-specifications "ResourceType=internet-gateway,Tags=[{Key=Name,Value=${NAME_PREFIX}-igw},{Key=Lab,Value=week-05}]" --query 'InternetGateway.InternetGatewayId' --output text)"
aws ec2 attach-internet-gateway --region "$REGION" --vpc-id "$VPC_ID" --internet-gateway-id "$IGW_ID"

PUBLIC_RT="$(aws ec2 create-route-table --region "$REGION" --vpc-id "$VPC_ID" --tag-specifications "ResourceType=route-table,Tags=[{Key=Name,Value=${NAME_PREFIX}-public-rt},{Key=Lab,Value=week-05}]" --query 'RouteTable.RouteTableId' --output text)"
aws ec2 create-route --region "$REGION" --route-table-id "$PUBLIC_RT" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW_ID" >/dev/null
aws ec2 associate-route-table --region "$REGION" --route-table-id "$PUBLIC_RT" --subnet-id "$PUBLIC_1" >/dev/null
aws ec2 associate-route-table --region "$REGION" --route-table-id "$PUBLIC_RT" --subnet-id "$PUBLIC_2" >/dev/null

EIP_ALLOC="$(aws ec2 allocate-address --region "$REGION" --domain vpc --tag-specifications "ResourceType=elastic-ip,Tags=[{Key=Name,Value=${NAME_PREFIX}-nat-eip},{Key=Lab,Value=week-05}]" --query AllocationId --output text)"
NAT_ID="$(aws ec2 create-nat-gateway --region "$REGION" --subnet-id "$PUBLIC_1" --allocation-id "$EIP_ALLOC" --tag-specifications "ResourceType=natgateway,Tags=[{Key=Name,Value=${NAME_PREFIX}-nat},{Key=Lab,Value=week-05}]" --query NatGateway.NatGatewayId --output text)"

jq -n --arg region "$REGION" --arg vpc "$VPC_ID" --arg public1 "$PUBLIC_1" --arg public2 "$PUBLIC_2" --arg private1 "$PRIVATE_1" --arg private2 "$PRIVATE_2" --arg igw "$IGW_ID" --arg publicrt "$PUBLIC_RT" --arg eip "$EIP_ALLOC" --arg nat "$NAT_ID" '{region:$region,vpc:$vpc,public_subnets:[$public1,$public2],private_subnets:[$private1,$private2],igw:$igw,public_route_table:$publicrt,eip_allocation:$eip,nat_gateway:$nat}' > "$STATE_FILE"

aws ec2 wait nat-gateway-available --region "$REGION" --nat-gateway-ids "$NAT_ID"
PRIVATE_RT="$(aws ec2 create-route-table --region "$REGION" --vpc-id "$VPC_ID" --tag-specifications "ResourceType=route-table,Tags=[{Key=Name,Value=${NAME_PREFIX}-private-rt},{Key=Lab,Value=week-05}]" --query 'RouteTable.RouteTableId' --output text)"
aws ec2 create-route --region "$REGION" --route-table-id "$PRIVATE_RT" --destination-cidr-block 0.0.0.0/0 --nat-gateway-id "$NAT_ID" >/dev/null
aws ec2 associate-route-table --region "$REGION" --route-table-id "$PRIVATE_RT" --subnet-id "$PRIVATE_1" >/dev/null
aws ec2 associate-route-table --region "$REGION" --route-table-id "$PRIVATE_RT" --subnet-id "$PRIVATE_2" >/dev/null

BASTION_SG="$(aws ec2 create-security-group --region "$REGION" --vpc-id "$VPC_ID" --group-name "${NAME_PREFIX}-bastion-sg" --description 'Week 5 bastion SSH from learner IP' --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=${NAME_PREFIX}-bastion-sg},{Key=Lab,Value=week-05}]" --query GroupId --output text)"
PRIVATE_SG="$(aws ec2 create-security-group --region "$REGION" --vpc-id "$VPC_ID" --group-name "${NAME_PREFIX}-private-sg" --description 'Week 5 private SSH from bastion SG only' --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=${NAME_PREFIX}-private-sg},{Key=Lab,Value=week-05}]" --query GroupId --output text)"
aws ec2 authorize-security-group-ingress --region "$REGION" --group-id "$BASTION_SG" --protocol tcp --port 22 --cidr "${MY_IP}/32" >/dev/null
aws ec2 authorize-security-group-ingress --region "$REGION" --group-id "$PRIVATE_SG" --protocol tcp --port 22 --source-group "$BASTION_SG" >/dev/null

BASTION_ID="$(aws ec2 run-instances --region "$REGION" --image-id "$AMI_ID" --instance-type t3.micro --key-name "$KEY_NAME" --subnet-id "$PUBLIC_1" --security-group-ids "$BASTION_SG" --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=${NAME_PREFIX}-bastion},{Key=Lab,Value=week-05}]" --query 'Instances[0].InstanceId' --output text)"
PRIVATE_ID="$(aws ec2 run-instances --region "$REGION" --image-id "$AMI_ID" --instance-type t3.micro --key-name "$KEY_NAME" --subnet-id "$PRIVATE_1" --security-group-ids "$PRIVATE_SG" --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=${NAME_PREFIX}-private},{Key=Lab,Value=week-05}]" --query 'Instances[0].InstanceId' --output text)"
aws ec2 wait instance-status-ok --region "$REGION" --instance-ids "$BASTION_ID" "$PRIVATE_ID"

BASTION_IP="$(aws ec2 describe-instances --region "$REGION" --instance-ids "$BASTION_ID" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)"
PRIVATE_IP="$(aws ec2 describe-instances --region "$REGION" --instance-ids "$PRIVATE_ID" --query 'Reservations[0].Instances[0].PrivateIpAddress' --output text)"
tmp="$(mktemp)"
jq --arg privatert "$PRIVATE_RT" --arg bastionsg "$BASTION_SG" --arg privatesg "$PRIVATE_SG" --arg bastionid "$BASTION_ID" --arg privateid "$PRIVATE_ID" --arg bastionip "$BASTION_IP" --arg privateip "$PRIVATE_IP" '. + {private_route_table:$privatert,bastion_sg:$bastionsg,private_sg:$privatesg,bastion_instance:$bastionid,private_instance:$privateid,bastion_public_ip:$bastionip,private_ip:$privateip}' "$STATE_FILE" > "$tmp"
mv "$tmp" "$STATE_FILE"

echo "Week 5 environment ready. State: $STATE_FILE"
echo "Bastion public IP: $BASTION_IP"
echo "Private instance IP: $PRIVATE_IP"
