# Week 4 — AWS Storage and Database Decision Guide

## Storage Service Comparison

| Service | Storage Type | Common Use Case | When to Use |
|---|---|---|---|
| Amazon S3 | Object storage | Files, backups, datasets | Use when storing large amounts of unstructured data. |
| Amazon EBS | Block storage | EC2 disks, application storage | Use when an EC2 instance needs persistent block storage. |
| Amazon EFS | Shared file storage | Shared Linux file systems | Use when multiple EC2 instances need concurrent file access. |
| Amazon RDS | Relational database | Structured data, SQL queries | Use when applications require relational data and SQL transactions. |
| Amazon DynamoDB | NoSQL database | Key-value and document workloads | Use when applications require scalable, low-latency key-based access. |

## Lab 4.1 — Amazon S3

- Created a private S3 bucket.
- Uploaded and retrieved training files.
- Configured a lifecycle rule to transition objects to Glacier Flexible Retrieval after 30 days.
- Verified all four S3 Block Public Access settings.
- Validated least-privilege IAM permissions.

## Lab 4.2 — Amazon RDS

- Deployed MySQL 8.4.13 on db.t4g.micro.
- Configured 20 GiB of storage.
- Disabled storage autoscaling.
- Disabled public database access.
- Allowed port 3306 only from the EC2 security group.
- Connected using a MariaDB client.
- Resolved database authentication issues by switching to self-managed credentials.
- Verified TLS encryption using TLS_AES_256_GCM_SHA384.

### Data Sanitization

- Inserted 5 synthetic property records.
- Removed all 17 designated PII columns.
- Reduced the schema from 22 to 5 columns.
- Remapped listing IDs to R100001 through R100005.
- Set L_ListingID as the primary key.
- Preserved all 5 records.

### Aggregate Query Results

| City | Property Count | Average Price |
|---|---:|---:|
| Sacramento | 2 | $500,000 |
| San Jose | 2 | $1,350,000 |
| San Diego | 1 | $850,000 |

## Lab 4.3 — DynamoDB

- Created the Properties table.
- Used L_ListingID as the partition key.
- Configured on-demand billing.
- Successfully inserted and retrieved record R100001.
- Saved verification results in dynamodb-result.json.

## Debug Lab 4.4 — RDS Connectivity

- Verified security group referencing for MySQL access.
- Verified successful database connectivity after configuration restoration.
- Confirmed all 5 property records remained accessible.

## Deviations from the Handbook

- Used MySQL 8.4.13 instead of MySQL 8.0.x.
- Used synthetic MLS data because authorization to upload real MLS data to a personal AWS account has not been confirmed.
- Configured AWS resources primarily through the AWS CLI.
- Real MLS data import remains pending authorization.

## Key Takeaways

- Select storage services based on access patterns and data structure.
- Apply least-privilege access to storage and databases.
- Keep databases private whenever possible.
- Verify data sanitization before running analytical queries.
- Delete unused AWS resources to prevent unnecessary costs.
