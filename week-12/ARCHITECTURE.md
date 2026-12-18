# Capstone Architecture

```mermaid
flowchart LR
  Dev[Developer] -->|git push main| GH[GitHub Actions]
  GH -->|OIDC, short-lived credentials| Role[IAM deploy role]
  Role -->|push image| ECR[(ECR)]
  Role -->|force new deployment| ECS
  User[Client, allowed IP only] -->|HTTP 80| ALB[Application Load Balancer<br/>2 public subnets]
  subgraph VPC[VPC 10.3.0.0/16, 2 AZs]
    ALB -->|8080 from ALB only| ECS[ECS Fargate service<br/>2 ARM64 tasks, private subnets]
    NAT[NAT Gateway] -.egress.-> Internet((Internet))
  end
  ECS -->|GetItem, Scan| DDB[(DynamoDB Properties)]
  ECS -.->|secret injected at start| SM[Secrets Manager]
  ECS --> CW[CloudWatch logs, metrics, dashboard, alarms]
  CW --> SNS[SNS email alerts]
  ECR -.->|image pull via NAT| ECS
```

What is consolidated or replaced from earlier weeks:

| Earlier week | In the capstone |
|---|---|
| Week 5 VPC with NAT | Same pattern, defined in Terraform |
| Week 6 ALB and Auto Scaling group on EC2 | ALB retargeted at an ECS service; EC2 and ASG replaced |
| Week 4 data | DynamoDB `Properties` with synthetic records (RDS not used) |
| Week 9 container | Same image approach, now reading DynamoDB |
| Week 10 pipeline | OIDC role and workflow wired to this service |
| Week 11 monitoring | Dashboard, alarms and SNS defined in Terraform |
