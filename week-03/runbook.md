# Week 3 — Compute: EC2

## Objective

Deploy the PropertyLite Flask API on Amazon EC2,
verify network connectivity, create an EBS snapshot,
and troubleshoot SSH connectivity issues.

## Architecture

- Region: us-east-1
- Operating System: Amazon Linux 2023
- Instance Type: t3.micro
- Instance Name: property-api-01
- Application: PropertyLite Flask API
- Application Port: 8080
- Storage: 8 GiB EBS root volume
- Network: Default VPC

## Lab 3.1 — EC2 Deployment

1. Created an RSA EC2 key pair named training-key.
2. Set the local private key permissions to 400.
3. Retrieved the Amazon Linux 2023 AMI using SSM.
4. Created a security group allowing SSH on port 22
   and HTTP on port 8080 from my public IP only.
5. Created an EC2 instance using the AWS CLI.
6. Used a user data script to install Python and Flask,
   deploy the application and sample CSV, and start
   the PropertyLite API.
7. Connected to the instance through SSH.
8. Verified cloud-init completed successfully.
9. Confirmed Python was listening on port 8080.

### API Test Results

| Endpoint | Result |
| --- | --- |
| GET /health | Passed: status ok |
| GET /properties | Passed: 3 property records |
| GET /properties/R100234 | Passed: Sacramento property |

## Lab 3.2 — EBS Snapshot

Created a snapshot of the 8 GiB root EBS volume.

- Snapshot progress: 100%
- Snapshot state: completed

A new EBS volume created from this snapshot would
contain the backed-up data from the original volume.

Snapshot creation was verified, but restoration
was not tested.

## Lab 3.3 — SSH Troubleshooting

Checked the following potential causes of SSH timeout:

- EC2 instance state: running
- Security group SSH port: 22
- Current public IP matched the security group rule
- Internet gateway was attached to the VPC
- Default route to the internet gateway was active

The My IP security group rule is static and does
not automatically update when the public IP changes.

If the public IP changes, update the SSH inbound
rule to the new IP address using a /32 CIDR.

This lab used non-disruptive diagnostic checks.
An SSH timeout was not intentionally reproduced.

## Deployment Troubleshooting

The initial HTTP requests failed while the EC2
instance was still initializing.

After waiting for the instance status checks,
the health endpoint returned successfully.

Subsequent SSH checks confirmed that cloud-init
had completed and the Flask application was running.

The exact cause of the initial connection failure
was not independently confirmed.

## Security Considerations

- Restricted SSH and application access to my IP.
- Kept the private SSH key outside the repository.
- Used sample property data instead of production data.
- Used the AWS CLI for infrastructure management.

## Key Takeaways

- A running EC2 instance does not guarantee that
  its application is ready.
- User data automates application bootstrapping.
- Security groups control inbound network access.
- EBS snapshots provide point-in-time backups.
- Public IP changes can cause SSH connectivity issues.
- Unused AWS resources must be cleaned up to avoid costs.

## Resource Cleanup

- EC2 instance terminated successfully.
- Root EBS volume deletion verified.
- EBS snapshot deletion verified.
- Training security group deleted successfully.
- SSH key pair retained for future labs.
- Billing verification pending.
