# Week 10 - CI/CD with GitHub Actions and OIDC

## Objective

Deploy PropertyLite automatically from GitHub to ECS without storing long-lived AWS access keys in GitHub.

## Status

Written, not yet run. The workflow, IAM role and scripts are ready, but nothing has been deployed or verified. A real run needs a push to GitHub, the OIDC provider and role to exist, and a running ECS service (the Week 9 stack is currently destroyed). See "Verification still to do".

## How it works

1. A push to `main` that changes `propertylite/` starts the workflow (it can also be started by hand).
2. GitHub issues the job a short-lived OIDC token.
3. The job exchanges that token for temporary AWS credentials by assuming `github-actions-deploy-role`.
4. It builds the image for ARM64, pushes it to ECR tagged `latest` and with the commit SHA, and forces a new ECS deployment.

Files: `.github/workflows/deploy.yml`, `setup-oidc.sh`, `cleanup-oidc.sh`.

## Why OIDC is safer than access keys in GitHub secrets

- **No long-lived secret exists.** An access key stored in GitHub works from anywhere until someone rotates it, and a leaked key stays valid. OIDC credentials expire after a short time.
- **Trust is scoped.** The role trust policy accepts only tokens for this repository and the `main` branch, with audience `sts.amazonaws.com`. A fork or another branch cannot assume it.
- **Nothing to rotate or leak** in repository settings, logs or forks.
- **Less privilege.** The role can push to one ECR repository and update one ECS service. The handbook example attaches the broad `AmazonECS_FullAccess` managed policy; I used a narrower inline policy instead.

## Decisions and deviations from the handbook

- **ARM64 build:** the task definition uses ARM64, but GitHub's runner is x86. The workflow uses QEMU and Buildx with `--platform linux/arm64`; a plain `docker build` would produce an image the task cannot run.
- **Least-privilege policy** instead of `AmazonECS_FullAccess` and the ECR PowerUser policy.
- **Role ARN in a repository variable** (`AWS_ROLE_ARN`), so the account ID is not committed.
- **The workflow file lives in `week-10/`** as the handbook asks. GitHub only runs workflows from the repository root `.github/workflows/`, so to activate it copy it there. I did not put it at the root, because it would run on the first push and fail until the role and ECS service exist.
- **Job-level permissions:** `id-token: write` is declared on the job, as Debug Lab 10.2 requires.

## Verification still to do

1. Run `setup-oidc.sh` (it creates an IAM OIDC provider and role) and save the printed role ARN as the repository variable `AWS_ROLE_ARN`.
2. Redeploy the Week 9 stack (ECR repository, image and ECS service).
3. Copy the workflow to `.github/workflows/deploy.yml`, change `/health` in `propertylite/app.py` to include a version marker, commit and push to `main`.
4. Confirm a green Actions run, a new ECS deployment, and the new `version` in the `/health` response.
5. Tear down the Week 9 stack and run `cleanup-oidc.sh`.

## Debug Lab 10.2 (not reproduced)

If the run fails at the credentials step with "Not authorized to perform sts:AssumeRoleWithWebIdentity", check in order: job-level `permissions: id-token: write`, the trust policy `sub` condition matching the repository and branch exactly, and the audience on both sides.
