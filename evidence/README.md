# Evidence — rubric mapping

Drop screenshots / command output / exported logs into this folder using the
filenames below. Each rubric item lists the artifact to capture and how to
produce it. (Filenames are suggestions; keep the rubric prefix.)

| Rubric item | Evidence file | How to produce it |
|-------------|---------------|-------------------|
| **NET-1** VPC, 2 AZs, public/private split | `NET-1-vpc-topology.png` | VPC console → Resource map; or `terraform plan` output showing 2 public + 2 private subnets |
| **NET-2** Single NAT (cost decision) | `NET-2-nat.png` | NAT gateways console (one NAT); cost rationale is in `terraform/vpc.tf` + README |
| **NET-3** S3 + DynamoDB gateway endpoints | `NET-3-endpoints.png` | VPC → Endpoints |
| **NET-4** SGs: ALB 80 from internet, app 8080 from ALB only, no SSH | `NET-4-security-groups.png` | EC2 → Security Groups (both SGs) |
| **HA-1** ASG spans 2 AZs, min 2 | `HA-1-asg-azs.png` | EC2 → Auto Scaling Groups → Instances (2 AZs) |
| **HA-2** Self-healing on instance kill | `HA-2-kill-instance.txt` | `scripts/kill_instance.sh` output (continuity + replacement) |
| **LB-1** ALB distributes across instances | `LB-1-xinstanceid.txt` | `curl -s -D - $URL/health` a few times; capture varying `X-Instance-Id` |
| **LB-2** Healthy host count | `LB-2-healthy-hosts.png`, `LB-02-target-group-healthy.png` | Target group → Targets (healthy), or dashboard widget |
| **AS-1** Target-tracking CPU 50% policy | `AS-1-scaling-policy.png` | ASG → Automatic scaling |
| **AS-2** Scale-out under load | `AS-2-loadtest.png` | Run `scripts/load_test.js`; capture dashboard CPU + instance count rising |
| **DR-1** PITR enabled on both tables | `DR-1-pitr.png` | DynamoDB → table → Backups (PITR on) |
| **DR-2** PITR restore with RTO | `DR-2-restore.txt` | `scripts/restore_test.sh` output (START/END/RTO) |
| **SEC-1** Cross-team download denied (403) | `SEC-1-403.txt`, `SEC-01-browser-403.png` | `scripts/deny_test.sh` (Test 1); browser screenshot of 403 page |
| **SEC-2** Auditor role S3 delete denied | `SEC-2-accessdenied.txt` | `scripts/deny_test.sh` (Test 2) |
| **SEC-3** Least-privilege IAM, no SSH, IMDSv2, secret in SSM | `SEC-3-iam.png` | IAM roles (ec2/lambda/auditor policies); `terraform/iam.tf`, `ssm.tf` |
| **SEC-4** S3 block public access + SSE + versioning | `SEC-4-s3.png` | S3 → submissions bucket → Permissions / Properties |
| **MON-1** CloudWatch dashboard | `MON-1-dashboard.png`, `MON-02-dashboard.png` | CloudWatch → Dashboards → `innovationfest-dashboard` (1-day view) |
| **MON-2** Lambda validator logs (validated/rejected) | `MON-2-lambda-logs.png` | CloudWatch Logs → `/aws/lambda/innovationfest-validator` |
| **MON-3** Budget $10 alert | `MON-3-budget.png` | AWS Billing → Budgets |

| **APP-01** Live app — validated/rejected submissions | `APP-01-upload-validated.png` | Browser: alice's submissions table showing `validated`, `rejected`, `pending` rows with reasons |
| **AS-03** ASG activity history (scale-out/in events) | `AS-03-asg-activity.png` | EC2 → Auto Scaling Groups → innovationfest-asg → Activity tab |
| **ARCH** Architecture Blueprint | `InnovationFest-Architecture-Blueprint.pdf` | Full architecture document |

## Suggested capture order for a live demo
1. `terraform apply` → `seed_users.py` → open ALB URL, log in, upload a PDF.
2. Refresh a few times → **LB-1** (X-Instance-Id changes).
3. Upload a non-PDF → **MON-2** (Lambda marks it `rejected`).
4. `deny_test.sh` → **SEC-1 / SEC-2**.
5. `load_test.js` → watch dashboard → **AS-2 / MON-1**.
6. `kill_instance.sh` → **HA-2**.
7. `restore_test.sh` → **DR-2**.
