# Week 6 Load Test Report

## Result summary

The PropertyLite Application Load Balancer returned a successful `/health` response and served three synthetic property records from instances distributed across two private subnets. Two targets were healthy before fault injection.

## Self-healing test

- Fault injected: terminated instance `i-03369c65b1a876830`
- Replacement instance: `i-0b5b79b4462a5a9ae`
- Started: 2026-12-18 05:36:24 UTC
- Two healthy targets restored: 2026-12-18 05:40:02 UTC
- Measured recovery interval: 3 minutes 38 seconds
- Result: PASS

The replacement criterion required a new instance ID that was absent before termination, plus restoration of two healthy ALB targets. The surviving instance alone was not counted as the replacement.

## CPU scale-out test

- Initial desired capacity: 2
- CPU load method: two sustained SHA-256 worker processes on each baseline instance, delivered through AWS Systems Manager
- Started: 2026-12-18 05:40:11 UTC
- Scale-out observed: 2026-12-18 05:44:44 UTC
- Desired capacity after scale-out: 4
- Measured interval to scale-out: 4 minutes 33 seconds
- Result: PASS

The target-tracking policy was configured for 50% average ASG CPU utilization with a maximum capacity of four. The policy raised desired capacity from two directly to four after CloudWatch received the sustained CPU measurements.

## Security and data notes

- Application instances were placed in private subnets.
- Port 8080 accepted traffic only from the ALB security group.
- Systems Manager was used for the load command, so no inbound SSH rule was required.
- Only synthetic property data was used.

## Evidence files

- `alb-target-health.png` - ALB target health after scaling
- `asg-scale-out-activity.png` - Auto Scaling Group scale-out activity
- `cloudwatch-cpu.png` - CloudWatch CPU spike
- `evidence/runtime/` - raw runtime results; excluded from Git because they contain short-lived identifiers
