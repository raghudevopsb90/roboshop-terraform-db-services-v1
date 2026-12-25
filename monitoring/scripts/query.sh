#!/usr/bin/env bash
# Runs a PromQL query. Usage: scripts/query.sh <workspace-alias> '<promql>'
set -euo pipefail
export AWS_REGION=us-east-1 AWS_PAGER=""
WS=$(aws amp list-workspaces --alias "$1" --query 'workspaces[0].workspaceId' --output text)
[ "$WS" != None ] || { echo "No Prometheus workspace named $1" >&2; exit 1; }
eval "$(aws configure export-credentials --format env)"
RESULT=$(curl -sSf -m 20 --aws-sigv4 "aws:amz:$AWS_REGION:aps" -K - \
  "https://aps-workspaces.$AWS_REGION.amazonaws.com/workspaces/$WS/api/v1/query" \
  --data-urlencode "query=$2" <<C
user = "$AWS_ACCESS_KEY_ID:$AWS_SECRET_ACCESS_KEY"
header = "X-Amz-Security-Token: ${AWS_SESSION_TOKEN:-}"
C
)
jq -e '.data.result | if length == 0 then "no data yet, try again in a minute" | halt_error(1) else . end' <<<"$RESULT"
