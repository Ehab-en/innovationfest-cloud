# InnovationFest — Cloud-Native Student Submission Platform

A production-grade AWS submission platform where the **infrastructure is the deliverable** — VPC, ALB, Auto Scaling, Lambda, DynamoDB, S3, IAM, CloudWatch, and Terraform, all wired together and stress-tested against a live rubric.

> **3rd place — Enterprise Cloud-Native Architecture Hackathon · UTAS Muscat · Nov 2026**

![App — file upload and validation](docs/screenshots/APP-01-upload-validated.png)

## Problem / What it does

The platform lets student teams submit PDF assignments. What makes it interesting is not the app itself — it is a deliberately simple Flask service. The value is in the cloud architecture surrounding it: multi-AZ high availability, CPU-triggered autoscaling, event-driven Lambda validation, least-privilege IAM, DynamoDB PITR disaster-recovery, and a CloudWatch observability dashboard. All infrastructure is Terraform. All rubric items (NET/HA/LB/AS/DR/SEC/MON) were proved with live evidence under real load.

## Tech Stack

| Layer | Technology |
|---|---|
| Infrastructure as Code | Terraform (AWS provider ~> 5.60) |
| Compute | EC2 (AL2023, t3.micro) behind ALB, Auto Scaling Group (min 2 / max 4) |
| Serverless | AWS Lambda (Python 3.12) — PDF validation on S3 upload |
| Storage | S3 (versioned, SSE, pre-signed POSTs) · DynamoDB (on-demand, PITR) |
| Networking | VPC, public/private subnets × 2 AZs, NAT gateway, VPC endpoints (S3/DDB) |
| Security | IMDSv2, least-privilege IAM roles, session secret in SSM Parameter Store |
| Observability | CloudWatch dashboard (ALB, ASG, EC2 CPU, Lambda invocations/errors) |
| App | Flask 3 + gunicorn, bcrypt auth |

## Key Results (live-tested, 2026-11-11)

| Rubric item | Result | Measured |
|---|---|---|
| High availability — instance kill | ✅ | 5 / 107 req failed during ~20 s failover blip; replaced in **2.5 min** |
| Autoscaling — CPU spike | ✅ | bcrypt load → CPU ~99.7% → scaled out 2 → **4 instances**; scaled back in |
| Disaster recovery (PITR restore) | ✅ | **RTO 255 s** (~4 min), **RPO < 5 min** (continuous PITR) |
| Security — cross-team isolation | ✅ | Cross-team GET → **HTTP 403**; auditor role → **AccessDenied** on S3 delete |
| Monitoring | ✅ | 6 CloudWatch widgets exported for full test window |

![CloudWatch monitoring dashboard](docs/screenshots/MON-02-dashboard.png)
![Cross-team 403 access denial](docs/screenshots/SEC-01-browser-403.png)

## Architecture

```
                      Internet
                         │  HTTP :80
                   ┌─────▼─────┐
                   │    ALB    │   (public subnets, 2 AZs)
                   └─────┬─────┘
                  :8080  │  (app SG allows 8080 only from ALB SG)
          ┌──────────────┼──────────────┐
    ┌─────▼─────┐                  ┌─────▼─────┐
    │ EC2 app   │  Auto Scaling    │ EC2 app   │   (private subnets, 2 AZs)
    │ (AZ a)    │  min2/des2/max4  │ (AZ b)    │   t3.micro, AL2023, IMDSv2
    └─────┬─────┘  CPU target 50%  └─────┬─────┘
          │  SSM Session Manager (no SSH)
          ▼
   ┌────────────┐   pre-signed POST    ┌──────────────┐  ObjectCreated
   │ DynamoDB   │◄────────────────────►│  S3 bucket   │─────────────┐
   │ users      │   pre-signed GET     │ submissions  │             │
   │ submissions│                      │ (versioned,  │             ▼
   │ (on-demand,│                      │  SSE, no pub)│      ┌─────────────┐
   │  PITR on)  │◄─────────────────────┼──────────────┼──────│   Lambda    │
   └────────────┘   status update      └──────────────┘      │  validator  │
          ▲   signing secret from SSM Parameter Store         │ (%PDF,size) │
          │                                                   └─────────────┘
    CloudWatch dashboard: ALB req, 5xx, healthy hosts, ASG count, EC2 CPU, Lambda
    AWS Budget $10 → email alert
    IAM: least-privilege EC2 + Lambda roles, read-only "auditor" role
```

## Repository Layout

```
terraform/      All infrastructure (VPC, EC2, ALB, ASG, Lambda, DDB, S3, IAM, monitoring)
app/            Flask application
lambda/         validator.py — event-driven PDF validator
scripts/        seed_users.py, load_test.js, kill_instance.sh, restore_test.sh, deny_test.sh
evidence/       Rubric mapping with measured numbers and artifact file references
docs/           Architecture blueprint PDF, final presentation PDF, screenshots
```

## How to Deploy

```bash
# 1. Authenticate (credentials never written to disk)
eval "$(aws configure export-credentials --profile hackathon --format env)"

# 2. Plan then apply
terraform -chdir=terraform init
terraform -chdir=terraform plan
terraform -chdir=terraform apply

# 3. Seed demo users (set passwords via env vars)
export SEED_STUDENT_PASS='...'
export SEED_JUDGE_PASS='...'
export SEED_ORGANIZER_PASS='...'
pip install boto3 bcrypt
python3 scripts/seed_users.py

# 4. Get the app URL
terraform -chdir=terraform output -raw alb_dns_name
```

## Teardown

```bash
terraform -chdir=terraform destroy
```

> Environment was torn down on 2026-11-14 after judging.

## Prerequisites

| Tool | Version |
|---|---|
| Terraform | ≥ 1.6 (tested on 1.17.1) |
| AWS CLI | v2 (2.40+) |
| Python | 3.x + `boto3`, `bcrypt` |
| k6 | any recent (for load testing) |

## Security notes

No secrets in the repo; `.gitignore` covers tfstate, `.terraform`, keys, `.env`.
Terraform state is local by default and may contain the generated secret — do not commit `*.tfstate` (already ignored).
Demo user passwords were removed from the repository history; set them via environment variables before running `seed_users.py`.
