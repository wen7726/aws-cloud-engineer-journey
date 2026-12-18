# Week 4 — Storage & Databases

## Lab 4.1 — S3 Bucket with Lifecycle Policy

### Configuration

- Region: us-east-1
- Bucket: my-training-bucket-wendy
- Block Public Access: all four settings enabled
- Lifecycle rule: archive-after-30-days
- Rule status: Enabled
- Transition period: 30 days
- Destination: S3 Glacier Flexible Retrieval

### Validation

- Successfully uploaded the Week 3 runbook.
- Verified both uploaded objects using AWS CLI.
- Confirmed all public access block settings.
- Confirmed the lifecycle rule was enabled.
- Allowed small objects to transition to Glacier.

### IAM Permission Testing

- PutObject: Allowed
- GetObject: Allowed
- ListBucket: AccessDenied
- ListAllMyBuckets: AccessDenied

### Key Takeaways

S3 provides scalable object storage.
Lifecycle policies automate storage class transitions
and can help optimize long-term storage costs.

IAM policies should grant only the permissions
required for a specific task.

The lifecycle configuration was verified.
The actual 30-day transition was not tested.

All configuration and validation steps were
performed using the AWS CLI.

## Lab 4.2 — RDS MySQL

Deployed a private MySQL instance, imported synthetic MLS-style records, removed the 17 PII columns,
remapped listing IDs to R100001–R100005 and ran the aggregate query. Evidence: `rds-sanitization.png`.
Full details and results are in `decision-guide.md`.

## Lab 4.3 — DynamoDB

Created the on-demand `Properties` table keyed on `L_ListingID` and verified put/get for R100001.
Evidence: `dynamodb-result.json`.

## Debug Lab 4.4 — RDS connectivity

The RDS security group allows port 3306 only from the EC2 security group. See `decision-guide.md`.

## Cost evidence

`w4-billing.png` shows the billing view captured during the week.
