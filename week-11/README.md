# Week 11 - Observability, Well-Architected and Cost Optimization

## Status

Written, not yet run. The scripts target the running capstone stack from `week-12/`, which is not deployed yet.

## Contents

- `dashboard.json` and `monitoring.sh`: create the CloudWatch dashboard and the CPU alarm using only the AWS CLI. The alarm sends to the SNS topic that Terraform creates in `week-12/`, so the email subscription is confirmed once.
- `load-test.sh`: sustained parallel requests against the ALB, then reports the alarm state. If real load does not push CPU over 70%, it forces the alarm with `set-alarm-state`. That only proves the notification path, and the output says so.
- `well-architected-review.md`: one gap and one fix for each of the six pillars.

## Verification still to do

1. Deploy `week-12/` and confirm the SNS subscription email.
2. Run `./monitoring.sh`, then `./load-test.sh`. Evidence goes to `evidence/`.
3. Lab 11.2 (Cost Explorer): in the console, group the last 7 days by service and record the top 3 cost drivers here, with a reason for each. This step needs your account and is not filled in yet.
4. Debug Lab 11.3: Container Insights is enabled on the cluster in Terraform. If a widget shows "No data available", check that setting first.
