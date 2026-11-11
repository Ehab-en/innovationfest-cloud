# InnovationFest — Indicative Monthly Cost (eu-north-1)

Pricing sourced from the **AWS Pricing API** (`aws pricing get-products`) on **2026-11-11**.
All figures are in USD, exclusive of tax.

---

## Assumptions

| Item | Assumed value |
|------|--------------|
| Hours per month | 730 (full calendar month) |
| EC2 baseline | 2 × t3.micro running 24/7 |
| EC2 burst | Scale out to 4 instances ~15 h/month under load |
| NAT data processed | 1 GB/month (demo traffic, mostly hits VPC endpoints) |
| ALB LCU | 0.5 LCU average (low-traffic demo app) |
| S3 storage | 100 MB total (PDF submissions + app zip) |
| S3 requests | 10,000 PUTs + 100,000 GETs per month |
| DynamoDB | 1,000 WRU + 10,000 RRU/month; < 1 MB stored |
| Lambda | ≤ 1,000 invocations × 128 MB × 2 s avg; within free tier |
| CloudWatch logs | 100 MB Lambda validator logs ingested per month |
| CloudWatch dashboard | 1 dashboard (within the 3-dashboard free tier) |
| Public IPv4 addresses | 3 in-use: 1 NAT EIP + 2 ALB nodes (one per AZ) |

---

## Line-item breakdown

| Service | Detail | Unit price | Qty | Monthly cost |
|---------|--------|-----------|-----|-------------|
| **NAT Gateway** | Hourly | $0.046/hr | 730 h | **$33.58** |
| NAT Gateway | Data processed | $0.046/GB | 1 GB | $0.05 |
| **Public IPv4 — NAT EIP** | In-use IP | $0.005/hr | 730 h | **$3.65** |
| **ALB** | Hourly | $0.02394/hr | 730 h | **$17.48** |
| **Public IPv4 — ALB (×2)** | In-use IPs (2 AZ nodes) | $0.005/hr | 1,460 h | **$7.30** |
| ALB | LCU-hours | $0.0076/LCU-hr | 365 LCU-hr | $2.77 |
| **EC2 t3.micro × 2** | On-demand Linux | $0.0108/hr | 1,460 h | **$15.77** |
| EC2 t3.micro burst | 2 extra instances × 15 h | $0.0108/hr | 30 h | $0.32 |
| S3 Standard storage | 100 MB | $0.023/GB-mo | 0.1 GB | $0.00 |
| S3 PUT/POST requests | 10K × $0.005/1K | — | 10K | $0.05 |
| S3 GET requests | 100K × $0.0004/1K | — | 100K | $0.04 |
| DynamoDB on-demand | 1K WRU @ $0.67/M | — | — | $0.00 |
| DynamoDB on-demand | 10K RRU @ $0.1345/M | — | — | $0.00 |
| DynamoDB PITR backup | < 1 MB @ $0.21/GB-mo | — | — | $0.00 |
| Lambda | Within free tier (1M req, 400K GB-s) | — | — | **$0.00** |
| CloudWatch logs | 100 MB @ $0.54/GB | — | 0.1 GB | $0.05 |
| CloudWatch dashboard | 1 (within 3-dashboard free tier) | $0 | — | $0.00 |
| SSM Parameter Store | Standard parameter | $0 | 1 | $0.00 |
| VPC Gateway Endpoints | S3 + DynamoDB, Gateway type | $0 | 2 | $0.00 |

**Estimated monthly total: ~$81**

> The $10 budget alarm fires within **the first 3 days** of a fresh deployment.
> It is a notification trigger, not a hard stop — the project uses it for visibility.

---

## Cost breakdown by dominant driver

```
NAT Gateway hourly     $33.58  41 %  ← single biggest line item
ALB hourly             $17.48  22 %
EC2 (2× t3.micro)      $15.77  19 %
Public IPv4 (3 IPs)    $10.95  13 %  ← new $0.005/IP/hr charge (since Feb 2024)
LCU + everything else  $ 3.22   5 %
                      ─────────────
Total                  $81.00 100 %
```

---

## Cost-control decisions

| Decision | Saving vs. the alternative |
|----------|---------------------------|
| **Single NAT gateway** (not one per AZ) | Saves ~$33.58/mo (halves NAT hourly + EIP) |
| **t3.micro** instead of t3.small | Saves ~$7.88/mo per pair ($0.0216 vs $0.0108/hr) |
| **On-demand DynamoDB** instead of provisioned | Saves ~$2–5/mo for sporadic demo traffic |
| **Gateway VPC endpoints** for S3 + DynamoDB | Avoids NAT data-processing charge on those flows (free) |
| **Scale-in to 2** (ASG min=2) | Prevents idle instances above minimum |
| **Lambda 128 MB** (minimum useful) | Lowers GB-second cost (irrelevant at free-tier scale, good habit) |
| **14-day CloudWatch log retention** | Avoids log storage accumulation |
| **$10 budget alarm** | Email at 80 % forecast + 100 % actual; fires within ~3 days to signal cost is running |
| **Teardown after demo** | Eliminates all recurring charges (NAT + ALB + EC2 = $74/mo combined) |

---

## 48-hour hackathon actual estimate

| Component | Hrs | Cost |
|-----------|-----|------|
| NAT Gateway hourly | 48 | $2.21 |
| NAT EIP | 48 | $0.24 |
| ALB hourly | 48 | $1.15 |
| ALB public IPs (×2) | 96 | $0.48 |
| ALB LCU (0.5 avg) | 24 | $0.18 |
| EC2 (avg 2.3 instances, includes load-test burst) | ~110 inst-hrs | $1.19 |
| All other (S3, DynamoDB, Lambda, CloudWatch) | — | ~$0.05 |
| **Total** | | **~$5.50** |

The 48-hour run stays within the $10 budget notification threshold.
