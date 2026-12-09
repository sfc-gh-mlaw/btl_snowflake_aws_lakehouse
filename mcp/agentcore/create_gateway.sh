#!/usr/bin/env bash
# Snowflake x AWS Better Together for Lakehouse - Phase 6, branch B (AgentCore).
# Run in AWS CloudShell, in the same Region as the pre-work stack, after
# `bash put_secret.sh agentcore` has stored the PAT:
#
#   bash create_gateway.sh <mcp_server_url> <agentcore_gateway_role_arn>
#
# The PAT is read from Secrets Manager (btl-lakehouse/agentcore-pat) and handed to the
# AgentCore Identity token vault over stdin. It is never printed or written to disk.
set -euo pipefail

MCP_URL="${1:?usage: create_gateway.sh <mcp_server_url> <agentcore_gateway_role_arn>}"
ROLE_ARN="${2:?usage: create_gateway.sh <mcp_server_url> <agentcore_gateway_role_arn>}"
NAME_PREFIX="btl-lakehouse"
PROVIDER_ARN="" GATEWAY_ID="" TARGET_ID="" DONE=""

# If any step fails, remove what this run created, so no stored PAT is left behind.
rollback() {
  [ -n "$DONE" ] && return
  echo "Setup failed: removing what this run created" >&2
  [ -n "$TARGET_ID" ] && aws bedrock-agentcore-control delete-gateway-target --gateway-identifier "$GATEWAY_ID" --target-id "$TARGET_ID" >/dev/null 2>&1 && sleep 15
  [ -n "$GATEWAY_ID" ] && aws bedrock-agentcore-control delete-gateway --gateway-identifier "$GATEWAY_ID" >/dev/null 2>&1
  [ -n "$PROVIDER_ARN" ] && aws bedrock-agentcore-control delete-api-key-credential-provider --name "${NAME_PREFIX}-snowflake-pat" >/dev/null 2>&1
  echo "Fix the error above, then run this script again." >&2
}
trap rollback EXIT

SECRET_ID="btl-lakehouse/agentcore-pat"

echo "1/3 Storing the PAT (from Secrets Manager $SECRET_ID) as an AgentCore API key credential provider"
PROVIDER_ARN=$(SECRET_ID="$SECRET_ID" NAME="${NAME_PREFIX}-snowflake-pat" python3 -c '
import json, os, subprocess, sys
raw = subprocess.run(["aws", "secretsmanager", "get-secret-value", "--secret-id", os.environ["SECRET_ID"],
                      "--query", "SecretString", "--output", "text"], capture_output=True, text=True, check=True).stdout
token = json.loads(raw)["token"]
if token == "SET_IN_PHASE_6":
    sys.exit("The secret still holds the placeholder. Run: bash put_secret.sh agentcore")
out = subprocess.run(["aws", "bedrock-agentcore-control", "create-api-key-credential-provider",
                      "--name", os.environ["NAME"], "--api-key", "file:///dev/stdin",
                      "--query", "credentialProviderArn", "--output", "text"],
                     input=token, capture_output=True, text=True)
if out.returncode:
    sys.exit(out.stderr.strip())
print(out.stdout.strip())
')

echo "2/3 Creating the gateway (inbound auth: AWS IAM)"
read -r GATEWAY_ID GATEWAY_URL < <(aws bedrock-agentcore-control create-gateway \
  --name "${NAME_PREFIX}-gateway" --role-arn "$ROLE_ARN" \
  --protocol-type MCP --authorizer-type AWS_IAM \
  --query '[gatewayId, gatewayUrl]' --output text)
until [ "$(aws bedrock-agentcore-control get-gateway --gateway-identifier "$GATEWAY_ID" --query status --output text)" = "READY" ]; do
  sleep 5
done

echo "3/3 Adding the Snowflake managed MCP server as a target (Gateway runs tools/list now)"
TARGET_ID=$(aws bedrock-agentcore-control create-gateway-target \
  --gateway-identifier "$GATEWAY_ID" --name snowflake-lakehouse \
  --description "Snowflake-managed MCP server: CoffeeRUs Lakehouse Analyst (Cortex Agent)" \
  --target-configuration "{\"mcp\":{\"mcpServer\":{\"endpoint\":\"${MCP_URL}\"}}}" \
  --credential-provider-configurations "[{\"credentialProviderType\":\"API_KEY\",\"credentialProvider\":{\"apiKeyCredentialProvider\":{\"providerArn\":\"${PROVIDER_ARN}\",\"credentialParameterName\":\"Authorization\",\"credentialPrefix\":\"Bearer\",\"credentialLocation\":\"HEADER\"}}}]" \
  --query targetId --output text)
for _ in $(seq 1 60); do
  STATUS=$(aws bedrock-agentcore-control get-gateway-target --gateway-identifier "$GATEWAY_ID" --target-id "$TARGET_ID" --query status --output text)
  case "$STATUS" in
    READY) break ;;
    FAILED|SYNCHRONIZE_UNSUCCESSFUL)
      aws bedrock-agentcore-control get-gateway-target --gateway-identifier "$GATEWAY_ID" --target-id "$TARGET_ID" --query statusReasons
      exit 1 ;;
  esac
  sleep 5
done
[ "$STATUS" = "READY" ] || { echo "Target not READY after 5 minutes (status $STATUS)" >&2; exit 1; }
DONE=yes

echo
echo "Gateway ID : $GATEWAY_ID"
echo "Gateway URL: $GATEWAY_URL"
echo "Target     : $TARGET_ID ($STATUS)"
echo
echo "Next: python3 $(dirname "$0")/ask_gateway.py \"$GATEWAY_URL\""
