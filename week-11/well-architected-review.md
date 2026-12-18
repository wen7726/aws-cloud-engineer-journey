# Week 11 - Well-Architected Review of the Capstone

This is a design review of the capstone architecture in `week-12/`. It is based on what is built, not on measurements.

| Pillar | Gap | Fix |
|---|---|---|
| Operational Excellence | The pipeline builds and deploys but runs no tests or `terraform validate` first. | Add a CI job that runs the unit tests and `terraform fmt -check` and `validate` before the deploy job. |
| Security | The ALB serves plain HTTP, and the container runs as root. | Add an ACM certificate and an HTTPS listener (needs a domain name), and run the container as a non-root user. |
| Reliability | One NAT Gateway is a single point of failure for private-subnet egress, so an AZ failure in its zone would stop image pulls and Secrets Manager reads for new tasks. | Use one NAT Gateway per AZ, or add VPC endpoints for ECR, Secrets Manager and DynamoDB so tasks do not depend on the NAT. |
| Performance Efficiency | `/properties` does a full table Scan, which gets slower and more expensive as the table grows. | Add a global secondary index on `L_City` and use Query for city filters. |
| Cost Optimization | The NAT Gateway is the largest fixed cost of the stack. | Use a free DynamoDB gateway endpoint and other VPC endpoints, and tear the stack down when idle. |
| Sustainability | Two tasks run around the clock even with no traffic. | Keep ARM64 (already used), and add scheduled or target-tracking scaling so the service drops to one task when idle. |
