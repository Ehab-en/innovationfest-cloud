#!/usr/bin/env bash
# Security demo (SEC- evidence): two "access denied" proofs.
#
#   1. App-layer authz: a student logs in and tries to download a submission
#      that belongs to another team -> HTTP 403.
#   2. IAM least-privilege: assume the read-only "auditor" role and try to
#      delete an object in the submissions bucket -> AccessDenied.
#
# Usage:
#   eval "$(aws configure export-credentials --profile hackathon --format env)"
#   STUDENT_USER=alice STUDENT_PASS='<DEMO_PASSWORD>' FOREIGN_SUBMISSION_ID=<id-from-team-beta> \
#     scripts/deny_test.sh
set -uo pipefail

cd "$(dirname "$0")/.."

URL=$(terraform -chdir=terraform output -raw alb_dns_name)
REGION=$(terraform -chdir=terraform output -raw region)
BUCKET=$(terraform -chdir=terraform output -raw submissions_bucket)
AUDITOR_ARN=$(terraform -chdir=terraform output -raw auditor_role_arn)

STUDENT_USER="${STUDENT_USER:-alice}"
STUDENT_PASS="${STUDENT_PASS:-<DEMO_PASSWORD>}"
FOREIGN_SUBMISSION_ID="${FOREIGN_SUBMISSION_ID:-}"

echo "==================================================================="
echo "TEST 1: cross-team download must return HTTP 403"
echo "==================================================================="
JAR=$(mktemp)
# Log in as the student (saves the session cookie).
curl -s -c "$JAR" -b "$JAR" -X POST "$URL/login" \
  --data-urlencode "username=$STUDENT_USER" \
  --data-urlencode "password=$STUDENT_PASS" -o /dev/null

if [ -z "$FOREIGN_SUBMISSION_ID" ]; then
  echo "  (set FOREIGN_SUBMISSION_ID to a team-beta submission id to exercise this fully)"
  echo "  Using a random id to show a non-authorized access attempt:"
  FOREIGN_SUBMISSION_ID="00000000-0000-0000-0000-000000000000"
fi

CODE=$(curl -s -b "$JAR" -o /dev/null -w "%{http_code}" \
  "$URL/download/$FOREIGN_SUBMISSION_ID")
echo "  GET /download/$FOREIGN_SUBMISSION_ID -> HTTP $CODE"
if [ "$CODE" = "403" ]; then
  echo "  PASS: access correctly denied (403)"
elif [ "$CODE" = "404" ]; then
  echo "  NOTE: 404 (id not found) — pass a real foreign submission id for the true 403 case"
else
  echo "  CHECK: expected 403, got $CODE"
fi
rm -f "$JAR"

echo
echo "==================================================================="
echo "TEST 2: auditor role (read-only) S3 delete must be AccessDenied"
echo "==================================================================="
echo "  Assuming $AUDITOR_ARN ..."
CREDS=$(aws sts assume-role --role-arn "$AUDITOR_ARN" \
  --role-session-name deny-test --region "$REGION" \
  --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)

read -r AK SK ST <<< "$CREDS"

OUT=$(AWS_ACCESS_KEY_ID="$AK" AWS_SECRET_ACCESS_KEY="$SK" AWS_SESSION_TOKEN="$ST" \
  aws s3api delete-object --bucket "$BUCKET" --key "submissions/anything.pdf" \
  --region "$REGION" 2>&1 || true)

echo "  delete-object result:"
echo "  $OUT" | sed 's/^/    /'
if echo "$OUT" | grep -qi "AccessDenied"; then
  echo "  PASS: auditor cannot delete (AccessDenied)"
else
  echo "  CHECK: expected AccessDenied"
fi
