#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE="$LAB_DIR/.lab-state.json"
REGION="${AWS_REGION:-us-east-1}"
PREFIX="training-w6"
[[ ! -f "$STATE" ]] || { echo "Week 6 state already exists" >&2; exit 1; }

AZ1="$(aws ec2 describe-availability-zones --region "$REGION" --filters Name=state,Values=available --query 'AvailabilityZones[0].ZoneName' --output text)"
AZ2="$(aws ec2 describe-availability-zones --region "$REGION" --filters Name=state,Values=available --query 'AvailabilityZones[1].ZoneName' --output text)"
AMI="$(aws ssm get-parameter --region "$REGION" --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)"

VPC="$(aws ec2 create-vpc --region "$REGION" --cidr-block 10.6.0.0/16 --tag-specifications "ResourceType=vpc,Tags=[{Key=Name,Value=${PREFIX}-vpc},{Key=Lab,Value=week-06}]" --query Vpc.VpcId --output text)"
aws ec2 modify-vpc-attribute --region "$REGION" --vpc-id "$VPC" --enable-dns-support '{"Value":true}'
aws ec2 modify-vpc-attribute --region "$REGION" --vpc-id "$VPC" --enable-dns-hostnames '{"Value":true}'
PUB1="$(aws ec2 create-subnet --region "$REGION" --vpc-id "$VPC" --availability-zone "$AZ1" --cidr-block 10.6.1.0/24 --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${PREFIX}-public-1},{Key=Lab,Value=week-06}]" --query Subnet.SubnetId --output text)"
PUB2="$(aws ec2 create-subnet --region "$REGION" --vpc-id "$VPC" --availability-zone "$AZ2" --cidr-block 10.6.2.0/24 --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${PREFIX}-public-2},{Key=Lab,Value=week-06}]" --query Subnet.SubnetId --output text)"
PRIV1="$(aws ec2 create-subnet --region "$REGION" --vpc-id "$VPC" --availability-zone "$AZ1" --cidr-block 10.6.101.0/24 --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${PREFIX}-private-1},{Key=Lab,Value=week-06}]" --query Subnet.SubnetId --output text)"
PRIV2="$(aws ec2 create-subnet --region "$REGION" --vpc-id "$VPC" --availability-zone "$AZ2" --cidr-block 10.6.102.0/24 --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${PREFIX}-private-2},{Key=Lab,Value=week-06}]" --query Subnet.SubnetId --output text)"
IGW="$(aws ec2 create-internet-gateway --region "$REGION" --tag-specifications "ResourceType=internet-gateway,Tags=[{Key=Name,Value=${PREFIX}-igw},{Key=Lab,Value=week-06}]" --query InternetGateway.InternetGatewayId --output text)"
aws ec2 attach-internet-gateway --region "$REGION" --vpc-id "$VPC" --internet-gateway-id "$IGW"
PUB_RT="$(aws ec2 create-route-table --region "$REGION" --vpc-id "$VPC" --tag-specifications "ResourceType=route-table,Tags=[{Key=Name,Value=${PREFIX}-public-rt},{Key=Lab,Value=week-06}]" --query RouteTable.RouteTableId --output text)"
aws ec2 create-route --region "$REGION" --route-table-id "$PUB_RT" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW" >/dev/null
aws ec2 associate-route-table --region "$REGION" --route-table-id "$PUB_RT" --subnet-id "$PUB1" >/dev/null
aws ec2 associate-route-table --region "$REGION" --route-table-id "$PUB_RT" --subnet-id "$PUB2" >/dev/null
EIP="$(aws ec2 allocate-address --region "$REGION" --domain vpc --tag-specifications "ResourceType=elastic-ip,Tags=[{Key=Name,Value=${PREFIX}-nat-eip},{Key=Lab,Value=week-06}]" --query AllocationId --output text)"
NAT="$(aws ec2 create-nat-gateway --region "$REGION" --subnet-id "$PUB1" --allocation-id "$EIP" --tag-specifications "ResourceType=natgateway,Tags=[{Key=Name,Value=${PREFIX}-nat},{Key=Lab,Value=week-06}]" --query NatGateway.NatGatewayId --output text)"

jq -n --arg region "$REGION" --arg vpc "$VPC" --arg pub1 "$PUB1" --arg pub2 "$PUB2" --arg priv1 "$PRIV1" --arg priv2 "$PRIV2" --arg igw "$IGW" --arg pubrt "$PUB_RT" --arg eip "$EIP" --arg nat "$NAT" '{region:$region,vpc:$vpc,public_subnets:[$pub1,$pub2],private_subnets:[$priv1,$priv2],igw:$igw,public_rt:$pubrt,eip:$eip,nat:$nat}' > "$STATE"

aws ec2 wait nat-gateway-available --region "$REGION" --nat-gateway-ids "$NAT"
PRIV_RT="$(aws ec2 create-route-table --region "$REGION" --vpc-id "$VPC" --tag-specifications "ResourceType=route-table,Tags=[{Key=Name,Value=${PREFIX}-private-rt},{Key=Lab,Value=week-06}]" --query RouteTable.RouteTableId --output text)"
aws ec2 create-route --region "$REGION" --route-table-id "$PRIV_RT" --destination-cidr-block 0.0.0.0/0 --nat-gateway-id "$NAT" >/dev/null
aws ec2 associate-route-table --region "$REGION" --route-table-id "$PRIV_RT" --subnet-id "$PRIV1" >/dev/null
aws ec2 associate-route-table --region "$REGION" --route-table-id "$PRIV_RT" --subnet-id "$PRIV2" >/dev/null

ALB_SG="$(aws ec2 create-security-group --region "$REGION" --vpc-id "$VPC" --group-name "${PREFIX}-alb-sg" --description 'Week 6 public ALB' --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=${PREFIX}-alb-sg},{Key=Lab,Value=week-06}]" --query GroupId --output text)"
APP_SG="$(aws ec2 create-security-group --region "$REGION" --vpc-id "$VPC" --group-name "${PREFIX}-app-sg" --description 'Week 6 app from ALB only' --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=${PREFIX}-app-sg},{Key=Lab,Value=week-06}]" --query GroupId --output text)"
aws ec2 authorize-security-group-ingress --region "$REGION" --group-id "$ALB_SG" --protocol tcp --port 80 --cidr 0.0.0.0/0 >/dev/null
aws ec2 authorize-security-group-ingress --region "$REGION" --group-id "$APP_SG" --protocol tcp --port 8080 --source-group "$ALB_SG" >/dev/null

TG="$(aws elbv2 create-target-group --region "$REGION" --name "${PREFIX}-tg" --protocol HTTP --port 8080 --vpc-id "$VPC" --target-type instance --health-check-path /health --health-check-interval-seconds 15 --healthy-threshold-count 2 --unhealthy-threshold-count 2 --query TargetGroups[0].TargetGroupArn --output text)"
ALB="$(aws elbv2 create-load-balancer --region "$REGION" --name "${PREFIX}-alb" --type application --scheme internet-facing --subnets "$PUB1" "$PUB2" --security-groups "$ALB_SG" --tags Key=Lab,Value=week-06 --query LoadBalancers[0].LoadBalancerArn --output text)"
aws elbv2 wait load-balancer-available --region "$REGION" --load-balancer-arns "$ALB"
LISTENER="$(aws elbv2 create-listener --region "$REGION" --load-balancer-arn "$ALB" --protocol HTTP --port 80 --default-actions Type=forward,TargetGroupArn="$TG" --query Listeners[0].ListenerArn --output text)"

ROLE="${PREFIX}-ssm-role"
PROFILE="${PREFIX}-profile"
TRUST_POLICY='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}'
aws iam create-role --role-name "$ROLE" --assume-role-policy-document "$TRUST_POLICY" --tags Key=Lab,Value=week-06 >/dev/null
aws iam attach-role-policy --role-name "$ROLE" --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
aws iam create-instance-profile --instance-profile-name "$PROFILE" --tags Key=Lab,Value=week-06 >/dev/null
aws iam add-role-to-instance-profile --instance-profile-name "$PROFILE" --role-name "$ROLE"
sleep 10

USER_DATA="$(base64 < "$LAB_DIR/user-data.sh" | tr -d '\n')"
LT_DATA="$(jq -n --arg ami "$AMI" --arg sg "$APP_SG" --arg profile "$PROFILE" --arg ud "$USER_DATA" '{ImageId:$ami,InstanceType:"t3.micro",SecurityGroupIds:[$sg],IamInstanceProfile:{Name:$profile},UserData:$ud,TagSpecifications:[{ResourceType:"instance",Tags:[{Key:"Name",Value:"training-w6-property-api"},{Key:"Lab",Value:"week-06"}]}]}')"
LT="$(aws ec2 create-launch-template --region "$REGION" --launch-template-name "${PREFIX}-template" --version-description week6 --launch-template-data "$LT_DATA" --tag-specifications "ResourceType=launch-template,Tags=[{Key=Lab,Value=week-06}]" --query LaunchTemplate.LaunchTemplateId --output text)"
ASG="${PREFIX}-asg"
aws autoscaling create-auto-scaling-group --region "$REGION" --auto-scaling-group-name "$ASG" --launch-template "LaunchTemplateId=$LT,Version=\$Latest" --min-size 1 --max-size 4 --desired-capacity 2 --vpc-zone-identifier "$PRIV1,$PRIV2" --target-group-arns "$TG" --health-check-type ELB --health-check-grace-period 180 --tags Key=Name,Value=training-w6-property-api,PropagateAtLaunch=true Key=Lab,Value=week-06,PropagateAtLaunch=true
POLICY="$(aws autoscaling put-scaling-policy --region "$REGION" --auto-scaling-group-name "$ASG" --policy-name "${PREFIX}-cpu-50" --policy-type TargetTrackingScaling --target-tracking-configuration '{"PredefinedMetricSpecification":{"PredefinedMetricType":"ASGAverageCPUUtilization"},"TargetValue":50.0,"DisableScaleIn":false}' --query PolicyARN --output text)"
DNS="$(aws elbv2 describe-load-balancers --region "$REGION" --load-balancer-arns "$ALB" --query LoadBalancers[0].DNSName --output text)"

tmp="$(mktemp)"; jq --arg privrt "$PRIV_RT" --arg albsg "$ALB_SG" --arg appsg "$APP_SG" --arg tg "$TG" --arg alb "$ALB" --arg listener "$LISTENER" --arg role "$ROLE" --arg profile "$PROFILE" --arg lt "$LT" --arg asg "$ASG" --arg policy "$POLICY" --arg dns "$DNS" '. + {private_rt:$privrt,alb_sg:$albsg,app_sg:$appsg,target_group:$tg,load_balancer:$alb,listener:$listener,iam_role:$role,instance_profile:$profile,launch_template:$lt,asg:$asg,scaling_policy:$policy,alb_dns:$dns}' "$STATE" > "$tmp"; mv "$tmp" "$STATE"

echo "Waiting for two healthy targets..."
for _ in $(seq 1 40); do
  HEALTHY="$(aws elbv2 describe-target-health --region "$REGION" --target-group-arn "$TG" --query 'length(TargetHealthDescriptions[?TargetHealth.State==`healthy`])' --output text)"
  [[ "$HEALTHY" == "2" ]] && break
  sleep 15
done
[[ "$(aws elbv2 describe-target-health --region "$REGION" --target-group-arn "$TG" --query 'length(TargetHealthDescriptions[?TargetHealth.State==`healthy`])' --output text)" == "2" ]]
curl -fsS "http://$DNS/health"
echo
echo "Week 6 environment ready: http://$DNS"
