# Week 6 - Elastic Load Balancing and Auto Scaling

## Architecture

PropertyLite runs on an Auto Scaling Group across two private subnets. An internet-facing Application Load Balancer spans two public subnets and forwards HTTP traffic to port 8080. The application security group accepts port 8080 only from the ALB security group. The target group checks `/health`. A target-tracking policy keeps average ASG CPU near 50%, with desired/min/max capacity of 2/1/4.

The lab uses three synthetic property records. No real MLS data is uploaded.

## Reproducible workflow

```bash
./week-06/deploy.sh
./week-06/test-self-healing.sh
./week-06/test-scale-out.sh
./week-06/cleanup.sh
```

## Validation criteria

- `/health` returns `{"status":"ok"}` through the ALB.
- `/properties` returns the synthetic listings through the ALB.
- Two targets are healthy before fault injection.
- Terminating one ASG instance results in a different replacement instance and two healthy targets.
- Sustained CPU load causes desired capacity to rise above two.

## Evidence

- `alb-target-health.png`: ALB target health after scaling
- `asg-scale-out-activity.png`: Auto Scaling Group scale-out activity
- `cloudwatch-cpu.png`: CloudWatch CPU spike
- `load-test-report.md`: measured self-healing and scale-out results
- Billing screenshot after teardown: not captured yet
