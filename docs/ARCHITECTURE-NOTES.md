# InnovationFest — Architecture Notes

Region: **eu-north-1 (EU Stockholm)** · Account: <ACCOUNT_ID>
All resources tagged `Project=innovationfest`.

---

## Component inventory

### VPC (`vpc-0f5c9c77ca7cd6834`)

| Setting | Value |
|---------|-------|
| CIDR | `10.0.0.0/16` |
| DNS support | enabled |
| DNS hostnames | enabled |
| Availability Zones | eu-north-1a, eu-north-1b |

**Subnets**

| Name | AZ | CIDR | Type |
|------|----|------|------|
| innovationfest-public-eu-north-1a | eu-north-1a | `10.0.0.0/24` | public, `map_public_ip_on_launch=true` |
| innovationfest-public-eu-north-1b | eu-north-1b | `10.0.1.0/24` | public, `map_public_ip_on_launch=true` |
| innovationfest-private-eu-north-1a | eu-north-1a | `10.0.10.0/24` | private (EC2 AZ-a) |
| innovationfest-private-eu-north-1b | eu-north-1b | `10.0.11.0/24` | private (EC2 AZ-b) |

**Route tables**

| Table | Routes |
|-------|--------|
| `innovationfest-public-rt` | `0.0.0.0/0 → igw` (shared by both public subnets) |
| `innovationfest-private-rt-eu-north-1a` | `0.0.0.0/0 → nat-036ae6c2a2a048362` |
| `innovationfest-private-rt-eu-north-1b` | `0.0.0.0/0 → nat-036ae6c2a2a048362` |

Both private subnets share the **single NAT** (cost decision: halves NAT hourly).

**NAT Gateway** (`nat-036ae6c2a2a048362`)

| Setting | Value |
|---------|-------|
| Subnet | innovationfest-public-eu-north-1a (`10.0.0.0/24`) |
| EIP | `eipalloc-09f29973910e5b926` / `13.62.91.19` |

**VPC Endpoints (Gateway, free)**

| Endpoint | Service | Route tables |
|----------|---------|-------------|
| `vpce-01266af1bae91d968` | `com.amazonaws.eu-north-1.s3` | both private RTs |
| `vpce-09b8d7ad73b5f93ab` | `com.amazonaws.eu-north-1.dynamodb` | both private RTs |

---

### Security Groups

**ALB SG** (`sg-088b4b386c2f0bb88` — `innovationfest-alb-sg`)

| Direction | Protocol | Port | Source |
|-----------|----------|------|--------|
| Ingress | TCP | 80 | `0.0.0.0/0` (internet) |
| Egress | all | all | `0.0.0.0/0` |

**App SG** (`sg-030955a388a37eef3` — `innovationfest-app-sg`)

| Direction | Protocol | Port | Source |
|-----------|----------|------|--------|
| Ingress | TCP | 8080 | ALB SG (`sg-088b4b386c2f0bb88`) only |
| Egress | all | all | `0.0.0.0/0` (SSM agent + package manager via NAT) |

No port 22 anywhere — access is via SSM Session Manager only.

---

### Application Load Balancer

| Setting | Value |
|---------|-------|
| Name | `innovationfest-alb` |
| ARN suffix | `app/innovationfest-alb/de3e58c2ba4fbe64` |
| DNS | `innovationfest-alb-1220649402.eu-north-1.elb.amazonaws.com` |
| Type | internet-facing, application |
| Subnets | public-eu-north-1a, public-eu-north-1b |
| Security group | `innovationfest-alb-sg` |
| Listener | HTTP :80 → forward to `innovationfest-tg` |

**Target Group** (`innovationfest-tg`, TG ARN suffix `targetgroup/innovationfest-tg/0cac67c4317be6bb`)

| Setting | Value |
|---------|-------|
| Protocol / Port | HTTP / 8080 |
| Health check path | `/health` |
| Health check interval | 15 s |
| Health check timeout | 5 s |
| Healthy threshold | 2 consecutive checks |
| Unhealthy threshold | 2 consecutive checks |
| Matcher | HTTP 200 |
| Deregistration delay | 15 s (short for demo) |

---

### Auto Scaling Group

| Setting | Value |
|---------|-------|
| Name | `innovationfest-asg` |
| Min / Desired / Max | 2 / 2 / 4 |
| Subnets | private-eu-north-1a, private-eu-north-1b |
| Health check type | ELB |
| Health check grace period | 90 s |
| Default cooldown | 30 s |
| Group metrics | GroupInServiceInstances, GroupDesiredCapacity, GroupMinSize, GroupMaxSize, GroupPendingInstances, GroupTerminatingInstances (1-min granularity) |
| Instance refresh | Rolling, `min_healthy_percentage=50` |

**Launch Template** (`lt-023a620b2e29807cc`)

| Setting | Value |
|---------|-------|
| AMI | Latest Amazon Linux 2023 x86_64 (via `/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64`) |
| Instance type | `t3.micro` |
| IMDSv2 | `http_tokens=required`, `http_put_response_hop_limit=2` |
| IAM profile | `innovationfest-ec2-profile` |
| Security group | `innovationfest-app-sg` |
| Key pair | none (SSH disabled) |

**Scaling Policy** — target tracking

| Setting | Value |
|---------|-------|
| Metric | `ASGAverageCPUUtilization` |
| Target | 50 % |
| Estimated warmup | 60 s |

---

### S3 Buckets

**Submissions bucket** (`innovationfest-submissions-b058166d`)

| Setting | Value |
|---------|-------|
| Versioning | Enabled |
| Encryption | SSE-S3 (AES-256) |
| Public access block | All four flags `true` |
| CORS | Methods: POST, GET; origins: ALB DNS only; `max_age_seconds=3000` |
| Event notification | `s3:ObjectCreated:*` on prefix `submissions/` → Lambda validator |

**Artifacts bucket** (`innovationfest-artifacts-b058166d`)

| Setting | Value |
|---------|-------|
| Versioning | Enabled |
| Encryption | SSE-S3 (AES-256) |
| Public access block | All four flags `true` |
| Contents | `app/app-<md5>.zip` (Flask app, keyed by MD5 for rolling refresh) |

---

### DynamoDB Tables

**`innovationfest-users`**

| Setting | Value |
|---------|-------|
| Billing | PAY_PER_REQUEST (on-demand) |
| Hash key | `username` (S) |
| PITR | Enabled |

**`innovationfest-submissions`**

| Setting | Value |
|---------|-------|
| Billing | PAY_PER_REQUEST (on-demand) |
| Hash key | `submission_id` (S) |
| GSI 1 | `team_id-index` — hash key `team_id` (S), projection ALL |
| GSI 2 | `assigned_judge-index` — hash key `assigned_judge` (S), projection ALL |
| PITR | Enabled |

---

### Lambda — Validator

| Setting | Value |
|---------|-------|
| Function name | `innovationfest-validator` |
| Runtime | Python 3.12 |
| Handler | `validator.handler` |
| Memory | 128 MB |
| Timeout | 30 s |
| Environment | `SUBMISSIONS_TABLE=innovationfest-submissions`, `MAX_BYTES=10485760` (10 MB) |
| Trigger | S3 ObjectCreated on `innovationfest-submissions-b058166d`, prefix `submissions/` |
| Log group | `/aws/lambda/innovationfest-validator`, retention 14 days |

The validator reads the first bytes of the uploaded object, checks the `%PDF` magic, verifies file size ≤ 10 MB, then calls `dynamodb:UpdateItem` to set `status=validated` or `status=rejected` with a reason.

---

### IAM Roles

**EC2 app role** (`innovationfest-ec2-role`)

| Statement sid | Actions | Resource scope |
|---------------|---------|---------------|
| `SubmissionsObjects` | `s3:PutObject`, `s3:GetObject` | `submissions-bucket/submissions/*` |
| `SubmissionsList` | `s3:ListBucket` | `submissions-bucket` where `s3:prefix` matches `submissions/*` |
| `ArtifactRead` | `s3:GetObject` | `artifacts-bucket/*` |
| `SubmissionsAndUsersTables` | `dynamodb:GetItem`, `PutItem`, `UpdateItem`, `Query`, `Scan` | `users` table, `submissions` table + all indexes |
| `ReadSessionSecret` | `ssm:GetParameter` | `/innovationfest/session-secret` only |
| *(managed policy)* | `AmazonSSMManagedInstanceCore` | — (SSM Session Manager) |

**Lambda validator role** (`innovationfest-lambda-role`)

| Statement sid | Actions | Resource scope |
|---------------|---------|---------------|
| `Logs` | `logs:CreateLogGroup`, `CreateLogStream`, `PutLogEvents` | `/aws/lambda/innovationfest-validator` log group and its streams only |
| `ReadSubmissionObjects` | `s3:GetObject` | `submissions-bucket/submissions/*` |
| `UpdateSubmissionStatus` | `dynamodb:UpdateItem` | `submissions` table only |

**Auditor role** (`innovationfest-auditor`)

| Setting | Value |
|---------|-------|
| Attached policy | `arn:aws:iam::aws:policy/ReadOnlyAccess` |
| Trust policy | `sts:AssumeRole` by `arn:aws:iam::<ACCOUNT_ID>:root` |
| Purpose | Demo target for `AccessDenied` test — `s3:DeleteObject` is not in ReadOnlyAccess |

---

### SSM Parameter Store

| Parameter | Type | Value |
|-----------|------|-------|
| `/innovationfest/session-secret` | `SecureString` | 48-char random string (Terraform-generated, not in repo) |

---

### CloudWatch

**Dashboard** `innovationfest-dashboard` — 6 widgets (3 rows × 2 cols, 12-unit width each):

| Widget | Metric | Stat |
|--------|--------|------|
| ALB Request Count | `AWS/ApplicationELB / RequestCount` per ALB | Sum |
| Target 5XX | `AWS/ApplicationELB / HTTPCode_Target_5XX_Count` per ALB | Sum |
| Healthy Host Count | `AWS/ApplicationELB / HealthyHostCount` per TG+ALB | Average |
| ASG In-Service Instances | `AWS/AutoScaling / GroupInServiceInstances` per ASG | Average |
| EC2 CPU Utilization (ASG) | `AWS/EC2 / CPUUtilization` per ASG | Average |
| Lambda Validator Invocations/Errors | `AWS/Lambda / Invocations` + `Errors` per function | Sum |

**Budget alarm** (`innovationfest-monthly`)

| Setting | Value |
|---------|-------|
| Type | COST |
| Limit | $10 USD / month |
| Alert 1 | Forecasted > 80 % → email `ehabalmusallmi02@gmail.com` |
| Alert 2 | Actual > 100 % → email `ehabalmusallmi02@gmail.com` |

---

## Architecture diagram

```mermaid
graph TD
    Internet["🌐 Internet"]

    subgraph VPC["VPC 10.0.0.0/16 — eu-north-1"]
        subgraph Public["Public subnets"]
            IGW["Internet Gateway"]
            ALB["ALB\ninnovationfest-alb\nHTTP :80"]
            NAT["NAT Gateway\neu-north-1a\n13.62.91.19"]
        end

        subgraph Private["Private subnets"]
            EC2a["EC2 t3.micro\neu-north-1a\n10.0.10.0/24"]
            EC2b["EC2 t3.micro\neu-north-1b\n10.0.11.0/24"]
        end

        VPCE_S3["VPC Endpoint\nS3 Gateway"]
        VPCE_DDB["VPC Endpoint\nDynamoDB Gateway"]
    end

    subgraph AWS["AWS Services (via endpoints)"]
        S3S["S3 Submissions\nversioned · SSE · no-pub"]
        S3A["S3 Artifacts\nversioned · SSE"]
        DDBu["DynamoDB users\non-demand · PITR"]
        DDBs["DynamoDB submissions\non-demand · PITR · 2 GSIs"]
        Lambda["Lambda validator\npython3.12 · 128 MB · 30 s"]
        SSM["SSM SecureString\n/innovationfest/session-secret"]
        SSMAgent["SSM Session Manager\n(no SSH / no port 22)"]
        CW["CloudWatch\ndashboard + logs"]
        Budget["Budget alarm\n$10/mo"]
    end

    Internet -->|"HTTP :80"| ALB
    ALB -->|":8080 (from ALB SG only)"| EC2a
    ALB -->|":8080 (from ALB SG only)"| EC2b

    EC2a -->|"outbound internet"| NAT
    EC2b -->|"outbound internet"| NAT
    NAT --> IGW
    IGW --> Internet

    EC2a --> VPCE_S3
    EC2b --> VPCE_S3
    EC2a --> VPCE_DDB
    EC2b --> VPCE_DDB

    VPCE_S3 --> S3S
    VPCE_S3 --> S3A
    VPCE_DDB --> DDBu
    VPCE_DDB --> DDBs

    S3S -->|"ObjectCreated\nsubmissions/"| Lambda
    Lambda -->|"s3:GetObject"| S3S
    Lambda -->|"dynamodb:UpdateItem\nset status"| DDBs

    EC2a & EC2b -->|"ssm:GetParameter"| SSM
    EC2a & EC2b <-->|"SSM API (via NAT)"| SSMAgent

    EC2a & EC2b --> CW
    Lambda --> CW
    ALB --> CW
    CW --> Budget
```
