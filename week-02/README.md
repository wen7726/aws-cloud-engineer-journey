# Week 2 - IAM & Security Foundations

## Objective
Implement least-privilege access using AWS IAM
and validate permissions using IAM Access Analyzer
and the IAM Policy Simulator.

## Lab 2.1 - Least-Privilege S3 Policy
Created a custom IAM policy named
S3UploaderOnly-wendy and attached it to s3-test-user.

The policy allows s3:PutObject and s3:GetObject
only for objects within my-training-bucket-wendy.

The wildcard suffix (/*) scopes permissions
to objects inside the bucket.

Running aws s3 ls --profile s3test returned
AccessDenied, confirming that the user does not
have permission to list all S3 buckets.

## Lab 2.2 - IAM Access Analyzer
Verified that the account-level external access
analyzer was active in us-east-1.

Result: 0 active findings.

## Debug Lab 2.3 - IAM Access Denied
Used the IAM Policy Simulator through the AWS CLI
to validate resource ARN matching.

| Action | Resource | Result |
|---|---|---|
| s3:PutObject | Bucket object ARN | allowed |
| s3:GetObject | Bucket object ARN | allowed |
| s3:PutObject | Bucket ARN | implicitDeny |

Object-level actions require an object ARN.
A bucket ARN alone does not match the object
resource specified in the policy.

These results were verified through policy
simulation rather than a live S3 upload.

## Key Takeaways
- Grant only the permissions required for a task.
- Explicit deny takes precedence over allow.
- Bucket-level and object-level ARNs are different.
- Use a separate low-privilege IAM user for testing.
- Access Analyzer helps identify external access risks.

## Additional IAM Validation — Week 4

After creating the S3 training bucket, I verified
the IAM policy through actual AWS CLI operations
using the s3test profile.

| Action | Expected | Actual |
| --- | --- | --- |
| s3:PutObject | Allowed | Allowed |
| s3:GetObject | Allowed | Allowed |
| s3:ListBucket | Denied | AccessDenied |
| s3:ListAllMyBuckets | Denied | AccessDenied |

These results demonstrate that the custom IAM
policy grants the required object-level permissions
without granting bucket-level listing permissions.

All four tested permission behaviors matched
the expected least-privilege configuration.
