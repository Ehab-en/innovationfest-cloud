#!/usr/bin/env bash
# DR demo (DR- evidence): restore the submissions table from Point-in-Time
# Recovery into a NEW table, timing the restore to show an RTO figure.
#
# Usage:
#   eval "$(aws configure export-credentials --profile hackathon --format env)"
#   scripts/restore_test.sh
set -euo pipefail

cd "$(dirname "$0")/.."

SRC=$(terraform -chdir=terraform output -raw submissions_table)
REGION=$(terraform -chdir=terraform output -raw region)
TARGET="${SRC}-restore-$(date +%Y%m%d%H%M%S)"

START_EPOCH=$(date +%s)
START_TS=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "RTO START: $START_TS"
echo "Restoring $SRC -> $TARGET (latest restorable time)"

aws dynamodb restore-table-to-point-in-time \
  --source-table-name "$SRC" \
  --target-table-name "$TARGET" \
  --use-latest-restorable-time \
  --region "$REGION" >/dev/null

echo "Waiting for $TARGET to become ACTIVE..."
until [ "$(aws dynamodb describe-table --table-name "$TARGET" --region "$REGION" \
  --query 'Table.TableStatus' --output text 2>/dev/null)" = "ACTIVE" ]; do
  printf "."
  sleep 10
done
echo

END_EPOCH=$(date +%s)
END_TS=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "RTO END:   $END_TS"
echo "RTO (restore wall-clock): $((END_EPOCH - START_EPOCH)) seconds"

COUNT=$(aws dynamodb describe-table --table-name "$TARGET" --region "$REGION" \
  --query 'Table.ItemCount' --output text)
echo "Restored table item count (approx): $COUNT"
echo
echo "Clean up when done:  aws dynamodb delete-table --table-name $TARGET --region $REGION"
