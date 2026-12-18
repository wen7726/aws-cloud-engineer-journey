# Week 8 - Infrastructure as Code

## Objective

Reproduce the Week 5 VPC (public and private subnets across two AZs, Internet Gateway, one NAT Gateway) in Terraform.

## Workflow

```bash
terraform init      # download the AWS provider and the VPC module
terraform plan      # preview every change; creates nothing
terraform apply     # create the resources after reviewing the plan
terraform destroy   # delete everything Terraform created
```

- `plan` compares the configuration with the state file and shows what would change.
- `apply` makes the real API calls and records the result in state.
- `destroy` removes every resource in state.
- State maps configuration to real resources. Without it Terraform cannot tell what already exists. It can also contain sensitive values, so `*.tfstate` and `.terraform/` are in `.gitignore`.

## Cost

The single NAT Gateway costs about $0.045 per hour plus data processing, so the lab is destroyed right after evidence capture.

## Results (real output in `evidence/`)

- `terraform plan`: 19 to add, 0 to change, 0 to destroy.
- `terraform apply`: "Apply complete! Resources: 19 added, 0 changed, 0 destroyed." (`evidence/apply.txt`)
- Verification: the AWS CLI showed `training-vpc-tf` with CIDR `10.1.0.0/16` in state `available` (`evidence/vpc-check.txt`); `terraform state list` showed 19 resources (`evidence/state-list.txt`).
- `terraform destroy`: "Destroy complete! Resources: 19 destroyed." (`evidence/destroy.txt`)
- Post-destroy AWS CLI checks returned no `training-vpc-tf` VPC, no available NAT gateways and no Elastic IPs.

## Notes

- The module pins `terraform-aws-modules/vpc/aws` 5.8.1; the AWS provider resolved to 5.100.0 and is recorded in `.terraform.lock.hcl`, which is committed.
- State files, `.terraform/` and plan files are ignored by Git because state can contain sensitive values.
- Differences from Week 5: this version uses a different CIDR (`10.1.0.0/16`) and the community VPC module, which also manages the default NACL, route table and security group.
- Once a resource is managed by Terraform, change it only through Terraform. Console edits cause drift (Debug Lab 8.2); I did not reproduce drift in this lab.
