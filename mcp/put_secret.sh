#!/usr/bin/env bash
# Snowflake x AWS Better Together for Lakehouse - Phase 6.
# Store a Snowflake credential in the AWS Secrets Manager secret the pre-work stack created.
# Run in AWS CloudShell, in the same Region as the stack:
#
#   bash put_secret.sh agentcore   # branch B: the PAT for BTL_AGENTCORE_SVC
#   bash put_secret.sh quick       # branch A: client ID + secret for BTL_QUICK_OAUTH
#
# Input is hidden and is never echoed, logged or written to disk.
set -euo pipefail

case "${1:-}" in
  agentcore)
    SECRET_ID="btl-lakehouse/agentcore-pat"
    read -r -s -p "Snowflake PAT for BTL_AGENTCORE_SVC: " BTL_TOKEN; echo
    [ -n "$BTL_TOKEN" ] || { echo "Empty token" >&2; exit 1; }
    export BTL_TOKEN
    VALUE=$(python3 -c 'import json, os; print(json.dumps({"token": os.environ["BTL_TOKEN"]}))')
    unset BTL_TOKEN ;;
  quick)
    SECRET_ID="btl-lakehouse/quick-oauth"
    read -r -p "Client ID for BTL_QUICK_OAUTH: " BTL_CLIENT_ID
    read -r -s -p "Client secret (the one without '+'): " BTL_CLIENT_SECRET; echo
    case "$BTL_CLIENT_ID$BTL_CLIENT_SECRET" in
      *+*) echo "This value contains '+', which Quick sends as a space. Use the other client secret." >&2; exit 1 ;;
    esac
    [ -n "$BTL_CLIENT_ID" ] && [ -n "$BTL_CLIENT_SECRET" ] || { echo "Empty value" >&2; exit 1; }
    export BTL_CLIENT_ID BTL_CLIENT_SECRET
    VALUE=$(python3 -c 'import json, os; print(json.dumps({"client_id": os.environ["BTL_CLIENT_ID"], "client_secret": os.environ["BTL_CLIENT_SECRET"]}))')
    unset BTL_CLIENT_ID BTL_CLIENT_SECRET ;;
  *)
    echo "usage: put_secret.sh agentcore|quick" >&2; exit 2 ;;
esac

# Read the value from stdin, so it never appears in the process list
printf '%s' "$VALUE" | aws secretsmanager put-secret-value --secret-id "$SECRET_ID" \
  --secret-string file:///dev/stdin --query VersionId --output text >/dev/null
unset VALUE
echo "Stored in Secrets Manager: $SECRET_ID"
