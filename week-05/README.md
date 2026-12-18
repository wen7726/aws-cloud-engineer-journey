# Week 5 - Networking: VPC Deep Dive

## Architecture

- VPC: `10.0.0.0/16`
- Two public subnets in separate Availability Zones
- Two private subnets in separate Availability Zones
- Internet Gateway for public-subnet egress
- One NAT Gateway for private-subnet egress
- Bastion EC2 in a public subnet
- Private EC2 reachable through the bastion only

## Traffic path

The administrator connects from a single approved public IPv4 address to the bastion on TCP port 22. The private instance accepts SSH only when the source is the bastion security group. SSH ProxyJump keeps the private key on the administrator's computer. Internet-bound traffic from the private instance follows its private route table to the NAT Gateway in a public subnet, then through the Internet Gateway.

## Reproducible workflow

```bash
MY_IP="$(curl -fsS https://checkip.amazonaws.com | tr -d '\n')" ./week-05/deploy.sh
./week-05/verify.sh
./week-05/debug-route-test.sh
./week-05/cleanup.sh
```

The deployment state and raw runtime evidence are intentionally ignored by Git because they contain short-lived resource identifiers and IP addresses.

## Debug Lab 5.3

The private subnet was temporarily disassociated from the route table containing the NAT default route. SSH through the bastion continued over the VPC-local route, while an HTTPS request from the private instance timed out. Reassociating the private subnet with the private route table restored internet access. This demonstrates that a subnet is public or private because of explicit routing, not because of its name.

## Handbook deviation

The handbook demonstrates creation in the AWS console. This lab uses AWS CLI scripts so the exact environment is reproducible and teardown is reliable. The resulting architecture, security-group references, route associations, bastion path, NAT path, validation criteria, and cleanup are the same.

## Evidence

- `vpc-diagram.png`: architecture and traffic-path diagram
- `vpc-resource-map.png`: AWS VPC resource map with four subnets, route tables, Internet Gateway, and NAT Gateway
- `bastion-verification.png`: terminal proof of the VPC layout, SSH-through-bastion path, and private NAT egress
- `billing-screenshot.png`: post-teardown billing/credit view showing $0.00 estimated usage at capture time (billing data can be delayed)

## Teardown verification

The cleanup script terminated the two instances and deleted the NAT Gateway, Elastic IP, security groups, route tables, four subnets, Internet Gateway, and VPC. Post-cleanup AWS CLI checks returned empty results for active EC2 instances, NAT Gateways, Elastic IPs, EBS volumes, Week 5 VPCs, and Week 5 security groups.
