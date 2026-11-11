# Evidence summary — InnovationFest resilience / security test run

Run date: **2026-11-11** · Region **eu-north-1** · App
`http://innovationfest-alb-1220649402.eu-north-1.elb.amazonaws.com`
All command output is captured with per-line UTC timestamps; CloudWatch graphs
are exported as PNGs next to each test's log.

## Results

| Test | What it proves | Result | Measured numbers | Artifacts |
|------|----------------|--------|------------------|-----------|
| **APP-01** | Live app working end-to-end (upload, validate, reject) | ✅ PASS | alice's submission table shows `validated` (ok), `rejected` (content is not a PDF / missing %PDF header), `pending` rows | `APP-01-upload-validated.png` |
| **LB-01 / HA-01** | Load balancing + self-healing on instance kill | ✅ PASS | Terminated 1 instance; **5 failed `/health` requests out of 107** (one ~20 s blip: 2×ELB 502, 3×conn-fail) right after kill; **2 distinct instances** served traffic (X-Instance-Id switched); target went unhealthy (healthy hosts 2→1); ASG launched a replacement; **back to 2 healthy in ~2.5 min** (kill 08:48:31Z → 2 healthy 08:50:56Z) | `LB-01-HA-01-kill-instance.txt`, `HA-01-healthy-host-count.png`, `LB-02-target-group-healthy.png` |
| **AS-01** | Target-tracking CPU policy exists | ✅ PASS | `TargetTrackingScaling` @ `ASGAverageCPUUtilization` **target = 50%**, warmup 60 s, min2/desired2/max4 | `AS-01-scaling-policy.json` |
| **AS-02** | Scale-out under load, then scale-in | ✅ PASS | bcrypt login spike drove **ASG avg CPU ≈ 99.7%** (> 50%); **scaled out desired 2 → 4** (max instances = **4**) at 09:19:03Z (AlarmHigh); scaled **in 4 → 3 → 2** by 09:46:29Z (AlarmLow). ALB peak **≈ 1,662 req/min** | `AS-01-AS-02-load-test.txt`, `AS-02-scaling-activities.txt`, `AS-02-cpu.png`, `AS-02-ins.png`, `AS-02-req.png` |
| **AS-03** | ASG activity history (12 events: scale-out + scale-in + self-healing) | ✅ Captured | Console Activity tab shows 12 successful events: 2×launch (self-healing), 4×launch + 2×terminate (scale-out), 2×terminate (scale-in). All Successful | `AS-03-asg-activity.png` |
| **DR-01** | PITR restore + S3 versioning | ✅ PASS | **RTO = 255 s** (~4 m 15 s) to table `ACTIVE`; **row count verified 3 = 3**; **RPO < 5 min (≈ seconds)** — DynamoDB PITR continuous backup. S3: deleted a submission object (→404), **restored the prior version intact** (same version id, 193 bytes). Restored table deleted afterward | `DR-01-restore-test.txt` |
| **SEC-01** | Cross-team 403 + auditor AccessDenied | ✅ PASS | alice (team-alpha) → `GET /download/<team-beta id>` → **HTTP 403**; auditor role → `s3:DeleteObject` → **AccessDenied** ("no identity-based policy allows the s3:DeleteObject action") | `SEC-01-deny-test.txt`, `SEC-01-iam-{ec2,lambda,auditor}-role.json`, `SEC-01-browser-403.png` |
| **MON-01** | CloudWatch dashboard | ✅ Exported | All **6 dashboard widgets** exported for 08:45–09:50Z (ALB req, Target 5XX, HealthyHostCount, ASG In-Service, EC2 CPU, Lambda validator) | `MON-01-*.png`, `MON-01-dashboard-notes.txt`, `MON-02-dashboard.png` |

### Headline numbers
- **Failed requests during instance kill:** 5 / 107 (~4.7%), confined to a ~20 s failover blip.
- **Max instances during scale-out:** 4 (from a baseline of 2).
- **DR RTO:** 255 seconds. **DR RPO:** < 5 minutes (PITR, effectively seconds).
- **Peak CPU under load:** ~99.7% (target 50%). **Peak throughput:** ~1,662 req/min.

## Notes on test conduct
- **ASG group metrics** were disabled, so the native `GroupInServiceInstances`
  graph had no data. Fixed **properly in Terraform** (added `enabled_metrics`
  to `aws_autoscaling_group.app`; `terraform apply` = 1 in-place change, no
  replacement) before the load test, so AS-02 / MON-01 In-Service graphs are
  native. The HA-01 kill predates this, so its in-service evidence is the
  `HealthyHostCount` graph + per-minute `describe-auto-scaling-groups` log.
- **AS-02 load method:** the trivial `/health` endpoint is too cheap to move
  CPU (≈21% even at ~50k req/min), so `scripts/load_test.js` was changed to a
  **bcrypt login spike** (`POST /login`, cost-12) — a realistic deadline-rush
  that pushes real CPU past the unchanged 50% target.
- **Detailed (1-min) EC2 monitoring** was temporarily enabled on the running
  instances so the 50% target-tracking alarm (period 60 s ×3) reacted promptly
  (EC2 default is 5-min basic monitoring); it was disabled again afterward.
- The AS-02 log was **reconstructed from CloudWatch** (authoritative: CPU,
  Group Desired/In-Service, RequestCount, scaling activities) because the live
  driver process was killed during an idle gap after the ASG had already
  completed scale-out and scale-in.
- **No infrastructure was destroyed or recreated.** The only Terraform change
  was the additive `enabled_metrics` attribute.
- **Pending team-beta submission** (`submission_id=6b8368a6-b62d-4544-8359-02b26b30239e`,
  owner=carol, status=`pending`, created 2026-11-11T10:38:16Z) is intentionally left in
  `innovationfest-submissions`. It is part of the SEC-01 evidence trail — it is the
  cross-team object that alice (team-alpha) attempted to download and received HTTP 403.
  Do not delete this row.
- **NET-02 drift check:** `terraform plan` run on 2026-11-11 shows "No changes. Your
  infrastructure matches the configuration." Full output saved to `NET-02-no-drift.txt`.
- **SEC-02 IAM tightening (2026-11-11):** Lambda `Logs` statement resource narrowed from
  `arn:aws:logs:eu-north-1:<ACCOUNT_ID>:*` (all account log groups) to the two specific
  ARNs for `/aws/lambda/innovationfest-validator` (log group + `:*` for streams).
  `terraform apply` = 1 in-place change (`aws_iam_role_policy.lambda_policy`).
  Post-apply smoke test: valid PDF uploaded via pre-signed POST → Lambda set
  `status=validated` within 1 s. CloudWatch logs confirmed functional.
- **Architecture Blueprint:** Full architecture document added as
  `InnovationFest-Architecture-Blueprint.pdf`.
- **APP-02 Upload fix (2026-11-11):** Replaced `success_action_redirect` (S3 HTTPS→HTTP redirect
  caused browser stalls) with `success_action_status=201` handled by JS fetch; DynamoDB row is
  now created only after S3 confirms upload (via POST `/submit/confirm`), eliminating ghost
  "pending" rows. Lambda's `update_item` guarded with `attribute_exists` to prevent partial row
  creation on race. Ghost rows `a2c6abf5` and `a30ce160` (no S3 objects) deleted. Test: 3
  uploads (real PDF → `validated`, fake PDF → `rejected`, real PDF → `validated`) all completed
  without hanging and appear in alice's submission list. `terraform apply` = 3 in-place + 1
  replacement (Lambda + app.zip + launch template + ASG tag).
