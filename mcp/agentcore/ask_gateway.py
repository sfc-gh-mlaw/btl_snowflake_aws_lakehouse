"""Ask the golden question through an Amazon Bedrock AgentCore Gateway (AWS_IAM inbound auth).

Run in AWS CloudShell (it already has AWS credentials, boto3 and the Region set):

    python3 ask_gateway.py <gateway_url> ["question"]

The script signs each MCP JSON-RPC request with SigV4 (service bedrock-agentcore), runs
initialize -> tools/list -> tools/call, and prints the agent's answer. Only the Python
standard library and boto3/botocore are used.
"""
import json
import sys
import urllib.request

import boto3
from botocore.auth import SigV4Auth
from botocore.awsrequest import AWSRequest

GOLDEN = "What were Summer net revenue and units sold by bean origin?"
PROTOCOL_VERSION = "2025-06-18"


def mcp_call(url, method, params, request_id, session_id=None):
    session = boto3.Session()
    body = json.dumps({"jsonrpc": "2.0", "id": request_id, "method": method, "params": params})
    headers = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream"}
    if session_id:
        headers["Mcp-Session-Id"] = session_id
    signed = AWSRequest(method="POST", url=url, data=body, headers=headers)
    SigV4Auth(session.get_credentials(), "bedrock-agentcore", session.region_name).add_auth(signed)
    request = urllib.request.Request(url, data=body.encode(), headers=dict(signed.headers), method="POST")
    with urllib.request.urlopen(request, timeout=300) as resp:
        raw = resp.read().decode()
        new_session = resp.headers.get("Mcp-Session-Id", session_id)
    # Streamable HTTP may answer as JSON or as server-sent events ("data: {...}" lines).
    if raw.lstrip().startswith("{"):
        message = json.loads(raw)
    else:
        events = [json.loads(line[5:]) for line in raw.splitlines() if line.startswith("data:")]
        message = next(e for e in reversed(events) if e.get("id") == request_id)
    if "error" in message:
        raise SystemExit(f"{method} failed: {json.dumps(message['error'])}")
    return message["result"], new_session


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    url, question = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else GOLDEN)

    _, session_id = mcp_call(url, "initialize", {
        "protocolVersion": PROTOCOL_VERSION, "capabilities": {},
        "clientInfo": {"name": "btl-lab", "version": "1.0"}}, 1)

    tools, session_id = mcp_call(url, "tools/list", {}, 2, session_id)
    names = [t["name"] for t in tools.get("tools", [])]
    print("tools/list:", names)
    agent_tools = [n for n in names if "coffeerus_lakehouse" in n]
    if not agent_tools:
        raise SystemExit("No CoffeeRUs agent tool found. Check the gateway target status (READY?) and synchronize it.")

    print(f"\nAsking {agent_tools[0]}: {question}\n")
    result, _ = mcp_call(url, "tools/call", {"name": agent_tools[0], "arguments": {"text": question}}, 3, session_id)
    for item in result.get("content", []):
        if item.get("type") == "text":
            print(item["text"])


if __name__ == "__main__":
    main()
