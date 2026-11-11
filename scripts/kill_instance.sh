#!/usr/bin/env bash
# HA / self-healing demo (HA- evidence):
# Terminate ONE instance in the ASG, then curl the ALB in a loop to show the
# service stays up and X-Instance-Id keeps returning a live instance. The ASG
# replaces the terminated instance automatically.
#
# Usage:
#   eval "$(aws configure export-credentials --profile hackathon --format env)"
#   scripts/kill_instance.sh
set -euo pipefail

cd "$(dirname "$0")/.."

ASG=$(terraform -chdir=terraform output -raw asg_name)
URL=$(terraform -chdir=terraform output -raw alb_dns_name)
REGION=$(terraform -chdir=terraform output -raw region)

echo "ASG: $ASG"
echo "URL: $URL"

# Pick one in-service instance.
INSTANCE=$(aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names "$ASG" --region "$REGION" \
  --query "AutoScalingGroups[0].Instances[?LifecycleState=='InService']|[0].InstanceId" \
  --output text)

echo "Terminating instance: $INSTANCE"
aws ec2 terminate-instances --instance-ids "$INSTANCE" --region "$REGION" >/dev/null

echo "Polling the ALB every 2s for continuity (Ctrl-C to stop)..."
for i in $(seq 1 90); do
  TS=$(date +%T)
  CODE=$(curl -s -o /dev/null -w "%{http_code}" "$URL/health" || echo "000")
  IID=$(curl -s -D - -o /dev/null "$URL/health" | awk -F': ' 'tolower($1)=="x-instance-id"{print $2}' | tr -d '\r')
  echo "[$TS] #$i health=$CODE served-by=${IID:-?}"
  sleep 2
done
