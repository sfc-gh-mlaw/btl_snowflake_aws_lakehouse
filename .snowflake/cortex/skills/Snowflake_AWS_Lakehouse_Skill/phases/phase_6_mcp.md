# Phase 6: Act from AWS through a Snowflake-managed MCP server (34-43 min)

> **RULES**: Present every `📖` block in full. STOP at every marker. The participant chooses **one** branch: **A, AWS Quick** or **B, AgentCore**. Secrets (OAuth client secret, PAT) are shown only by the statements marked **SECRET**. Tell the participant to store them straight into AWS Secrets Manager with `put_secret.sh` and never paste them back into the chat.

---

### 📖 One governed tool for every AWS agent

The **Snowflake-managed MCP server** puts the Cortex Agent from Phase 5 behind the Model Context Protocol, so any MCP client can call it with no infrastructure to run. Two design choices to call out:

- **One tool, `CORTEX_AGENT_RUN`.** The client can only ask the agent, and the agent only answers through the semantic view. There is no raw SQL tool, so an AWS agent can't bypass the business definitions.
- **Least privilege.** `BTL_MCP_ROLE` can use the MCP server, the agent, the semantic view, the tables under it and the warehouse, and nothing else. Every call runs as that role, so Horizon policies apply to it.

> 🛑 **STOP** — Wait for **"go"** before executing.

---

**[EXECUTE AFTER "go"]** Common setup for both branches:

```sql
USE ROLE ACCOUNTADMIN;
USE SCHEMA BTL_LAKEHOUSE.CURATED;

CREATE OR REPLACE MCP SERVER BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_MCP
  FROM SPECIFICATION $$
  tools:
    - title: "CoffeeRUs Lakehouse Analyst"
      name: "coffeerus_lakehouse_analyst"
      type: "CORTEX_AGENT_RUN"
      identifier: "BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_AGENT"
      description: "Answers CoffeeRUs bean sales questions: net and gross revenue, units and transactions by bean origin, region, bean type, roast, season, channel, age group and date. Data is Apache Iceberg on AWS (S3 Tables + S3)."
  $$;

CREATE ROLE IF NOT EXISTS BTL_MCP_ROLE COMMENT = 'Better Together Lakehouse: MCP clients (Quick / AgentCore)';
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON WAREHOUSE BTL_WH TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON DATABASE BTL_LAKEHOUSE TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON SCHEMA BTL_LAKEHOUSE.CURATED TO ROLE BTL_MCP_ROLE;
GRANT SELECT ON ALL ICEBERG TABLES IN SCHEMA BTL_LAKEHOUSE.CURATED TO ROLE BTL_MCP_ROLE;
GRANT SELECT ON VIEW BTL_LAKEHOUSE.CURATED.FACT_BEAN_SALES_V TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON DATABASE BTL_GOLD_CLD TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON SCHEMA BTL_GOLD_CLD."coffeerus_gold" TO ROLE BTL_MCP_ROLE;
GRANT SELECT ON ALL ICEBERG TABLES IN SCHEMA BTL_GOLD_CLD."coffeerus_gold" TO ROLE BTL_MCP_ROLE;
GRANT SELECT ON SEMANTIC VIEW BTL_LAKEHOUSE.CURATED.BTL_SALES_SV TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON AGENT BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_AGENT TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON MCP SERVER BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_MCP TO ROLE BTL_MCP_ROLE;

DESCRIBE MCP SERVER BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_MCP;

-- Account host for MCP clients: org-account with hyphens, never underscores
SELECT LOWER(CURRENT_ORGANIZATION_NAME() || '-' || REPLACE(CURRENT_ACCOUNT_NAME(), '_', '-'))
         || '.snowflakecomputing.com' AS account_host,
       'https://' || account_host || '/api/v2/databases/BTL_LAKEHOUSE/schemas/CURATED/mcp-servers/BTL_LAKEHOUSE_MCP' AS mcp_server_url;
```

**Expected**:
- `DESCRIBE` shows one tool of type `CORTEX_AGENT_RUN`.
- CoCo shows `account_host` and `mcp_server_url`, and the participant keeps both for the next steps.

---

### 📖 Pre-flight: does your account have a network policy?

AWS Quick and AgentCore call Snowflake from **AWS public IP addresses**. If your account has an account-level network policy (common in production and corporate accounts), those calls are rejected with `INCOMING_REQUEST_BLOCKED` (error 390422). **Fresh trial accounts usually have no network policy and can skip this.**

**[EXECUTE AFTER "go"]**

```sql
SHOW PARAMETERS LIKE 'NETWORK_POLICY' IN ACCOUNT;
```

- **`value` is empty**: no account network policy. Skip to the branch choice.
- **`value` names a policy**: you'll need the extra **Network policy** step inside your branch. Ask your Snowflake administrator before you add it, because it allows one more source address into the account. The lab scopes the exception narrowly: to the Quick OAuth integration only (branch A), or to the lab service user only (branch B). It never changes the account policy.

> ⚠️ AWS doesn't publish source IP ranges for Quick's MCP traffic or for AgentCore Gateway. In the internal dry run (Nov 2026, us-west-2), both came from general **EC2 us-west-2** addresses.
> - **Branch B (PAT):** the blocked address appears in `LOGIN_HISTORY`, so you allow that exact address on the service user.
> - **Branch A (OAuth):** a blocked token request isn't logged, and user-level policies don't apply to OAuth. So you start with a permissive policy scoped to the lab integration only, then narrow it.
>
> In production, connect over AWS PrivateLink instead.

Then CoCo asks: **"Branch A (AWS Quick) or branch B (AgentCore)?"**

---

## Branch A: AWS Quick (OAuth, user signs in as themselves)

### 📖 How Quick signs in

Quick connects as an **MCP action connector** using **user authentication (OAuth)**.
- **Integration**: Snowflake issues OAuth tokens through a security integration, `BTL_QUICK_OAUTH`, that only allows `BTL_MCP_ROLE`.
- **Sign-in**: you sign in to Snowflake once in a pop-up, and every Quick call then runs as you, with `BTL_MCP_ROLE`.
- **Blocked roles**: Snowflake OAuth blocks `ACCOUNTADMIN`, `SECURITYADMIN` and `ORGADMIN` by default, so your session must use `BTL_MCP_ROLE`.

> 🛑 **STOP** — Ask for the **Region of AWS Quick** (for example `us-west-2`). Then wait for **"go"**.

**[EXECUTE AFTER "go"]**

```sql
USE ROLE ACCOUNTADMIN;

CREATE SECURITY INTEGRATION IF NOT EXISTS BTL_QUICK_OAUTH
  TYPE = OAUTH
  ENABLED = TRUE
  OAUTH_CLIENT = CUSTOM
  OAUTH_CLIENT_TYPE = 'CONFIDENTIAL'
  OAUTH_REDIRECT_URI = 'https://<quick_region>.quicksight.aws.amazon.com/sn/oauthcallback'
  OAUTH_ISSUE_REFRESH_TOKENS = TRUE
  OAUTH_REFRESH_TOKEN_VALIDITY = 86400
  PRE_AUTHORIZED_ROLES_LIST = ('BTL_MCP_ROLE')
  COMMENT = 'Better Together Lakehouse: AWS Quick MCP connector';

SET btl_me = CURRENT_USER();
GRANT ROLE BTL_MCP_ROLE TO USER IDENTIFIER($btl_me);

DESC USER IDENTIFIER($btl_me);
SELECT "value" AS default_role FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())) WHERE "property" = 'DEFAULT_ROLE';
```

Quick's connector form has no scope field, so the Snowflake session Quick opens always uses your **default role**. If `default_role` is anything other than `BTL_MCP_ROLE`:
- CoCo explains why. An admin default role (`ACCOUNTADMIN`, `SECURITYADMIN`, `ORGADMIN`) gets the sign-in blocked. Any other role signs in but can't see the MCP server, so Quick finds no actions.
- CoCo **asks for permission** to set `DEFAULT_ROLE = BTL_MCP_ROLE` for the lab, and records the original value so Phase 8 can restore it.
- Only after a yes, CoCo runs `ALTER USER IDENTIFIER($btl_me) SET DEFAULT_ROLE = BTL_MCP_ROLE;`.

**SECRET** (Snowflake SQL: CoCo runs it in Snowflake only when the participant has CloudShell open in another tab, ready to store the values. The participant never pastes SQL into CloudShell):

```sql
SELECT PARSE_JSON(SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('BTL_QUICK_OAUTH')):OAUTH_CLIENT_ID::STRING       AS client_id,
       PARSE_JSON(SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('BTL_QUICK_OAUTH')):OAUTH_CLIENT_SECRET::STRING   AS client_secret_1,
       PARSE_JSON(SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('BTL_QUICK_OAUTH')):OAUTH_CLIENT_SECRET_2::STRING AS client_secret_2;
```

Both secrets are valid. **Use one that contains no `+`.** Quick doesn't percent-encode the secret, so a `+` arrives as a space and the token request fails with `invalid_client`. If both secrets contain `+`, CoCo runs `ALTER SECURITY INTEGRATION BTL_QUICK_OAUTH REFRESH OAUTH_CLIENT_SECRET_2;` and checks again.

## ⏸ STOP — Store the client in AWS Secrets Manager (~1 min)

The pre-work stack created the secret **`btl-lakehouse/quick-oauth`** (stack output `QuickOAuthSecretName`) with a placeholder value. Store the real values there, so they live in your AWS account and not in a chat or a text file:

1. AWS console, same Region as the stack → **CloudShell**. Get the lab scripts. CloudShell has `git`, and the repo is public:
   ```bash
   git clone --depth 1 https://github.com/sfc-gh-mlaw/btl_snowflake_aws_lakehouse.git btl && cd btl/mcp
   ```
   (Or **Actions** → **Upload file** with `mcp/put_secret.sh` from your copy of the repo.)
2. Run it, then paste the client ID and the `+`-free secret when prompted. The secret input is hidden, and the script refuses a value containing `+`.
   ```bash
   bash put_secret.sh quick
   ```
3. You'll copy the values from **Secrets Manager** → `btl-lakehouse/quick-oauth` → **Retrieve secret value** in the next step.

## ⏸ STOP — Connect AWS Quick (~4 min)

1. Quick console → **Connectors** → **Create for your team** → **Model Context Protocol (MCP)**.
2. **Name** `CoffeeRUs Lakehouse`. **MCP server endpoint**: `mcp_server_url`. **Connection type**: Public network → **Next**.
3. Authentication: **User authentication (OAuth)**:
   - **Client ID / Client secret**: from Secrets Manager → `btl-lakehouse/quick-oauth` → **Retrieve secret value**
   - **Authorization URL**: `https://<account_host>/oauth/authorize`
   - **Token URL**: `https://<account_host>/oauth/token-request`
   - **Redirect URL**: keep the value Quick shows
4. **Create and continue**. Sign in to Snowflake in the pop-up and allow access.
5. Quick discovers one action, `coffeerus_lakehouse_analyst`. Turn it on and open a chat with it.
6. Ask: **"What were Summer net revenue and units sold by bean origin?"**

> ⚠️ If Quick's Redirect URL is different from `https://<quick_region>.quicksight.aws.amazon.com/sn/oauthcallback`, CoCo runs `ALTER SECURITY INTEGRATION BTL_QUICK_OAUTH SET OAUTH_REDIRECT_URI = '<value Quick shows>';`. This keeps the client ID and secret, then you retry sign-in.

| Quick error | Fix |
|---|---|
| `invalid_client`, but the Snowflake sign-in pop-up worked | Most likely the **account network policy blocks the token request** from Quick's servers. This leaves no `LOGIN_HISTORY` row. Do the **Network policy (branch A)** step below. Otherwise, the secret contains `+` (paste the other one), or the redirect URL doesn't match (see the note above) |
| `invalid_client` and no sign-in pop-up | Redirect URL mismatch. Align `OAUTH_REDIRECT_URI` with Quick's Redirect URL |
| Role blocked / not authorized | The default role is a blocked admin role. See the `DEFAULT_ROLE` step |
| No actions discovered | The default role isn't `BTL_MCP_ROLE` (see the `DEFAULT_ROLE` step), or `GRANT USAGE ON MCP SERVER` is missing. Re-run the common setup grants |

#### Network policy (branch A, only if the pre-flight found an account network policy)

AWS Quick calls Snowflake's **token endpoint** from a pool of AWS addresses that AWS doesn't publish. The published QuickSight ranges are for data sources, not for this. A block at the token endpoint isn't logged, so you can't look up the address first. Two rules apply:
- The exception must be on the **OAuth integration**. Snowflake ignores user-level network policies for OAuth token requests.
- Start permissive, then narrow it using the addresses logged after the first success.

1. With your administrator's OK, attach an integration-only policy:
   ```sql
   CREATE NETWORK RULE IF NOT EXISTS BTL_LAKEHOUSE.CURATED.BTL_QUICK_RULE
     TYPE = IPV4 MODE = INGRESS VALUE_LIST = ('0.0.0.0/0')
     COMMENT = 'Better Together Lakehouse: AWS Quick token traffic, scoped to BTL_QUICK_OAUTH only';
   CREATE NETWORK POLICY IF NOT EXISTS BTL_QUICK_NP
     ALLOWED_NETWORK_RULE_LIST = ('BTL_LAKEHOUSE.CURATED.BTL_QUICK_RULE')
     COMMENT = 'Better Together Lakehouse: applies to BTL_QUICK_OAUTH only';
   ALTER SECURITY INTEGRATION BTL_QUICK_OAUTH SET NETWORK_POLICY = BTL_QUICK_NP;
   ```
   - **What this changes:** only traffic that authenticates through `BTL_QUICK_OAUTH`. The account policy still governs Snowsight, drivers and everything else.
   - **What still protects a token:** your interactive Snowflake sign-in (with MFA if you use it), the client secret, and the only allowed role `BTL_MCP_ROLE`, which can only run the lab agent.
2. Retry the sign-in in Quick.
3. After a successful question, list the addresses Quick actually used:
   ```sql
   SELECT DISTINCT client_ip
   FROM TABLE(SNOWFLAKE.INFORMATION_SCHEMA.LOGIN_HISTORY(TIME_RANGE_START => DATEADD(hour, -2, CURRENT_TIMESTAMP())))
   WHERE is_success = 'YES' AND first_authentication_factor = 'OAUTH_ACCESS_TOKEN';
   ```
   For production, collect these over several sessions, then replace `0.0.0.0/0` with their range using `ALTER NETWORK RULE ... SET VALUE_LIST`. Pinning a single address can break the connector silently, because the pool spans more than one prefix. In the internal dry run (us-west-2), one session used both `52.38.173.114` and `54.188.92.68`. Phase 8 drops this policy.

**Expected**: Quick returns the same 8 origins, with a total of **$79,153.77 / 6,263 units**.

---

## Branch B: Amazon Bedrock AgentCore Gateway (service user + PAT, from CloudShell)

### 📖 How AgentCore signs in

AgentCore Gateway turns the Snowflake MCP server into a **gateway target**. Any agent built on AgentCore, Strands or another MCP framework can then call it through a single AWS endpoint.
- **Outbound, Gateway to Snowflake**: an **API key** credential provider holds a Snowflake **programmatic access token (PAT)** for a dedicated **service user**. The token is restricted to `BTL_MCP_ROLE` and valid for 30 days, the length of a Snowflake trial account, so the gateway keeps working after the session. Phase 8 cleanup removes it with the service user.
- **Inbound, you to the Gateway**: **AWS IAM**. AWS CloudShell signs each request with your AWS credentials.
- **Network policy**: Snowflake normally requires one before a PAT works. For the lab, an **authentication policy on this one service user only** relaxes that requirement (`ENFORCED_NOT_REQUIRED`). Any network policy that does apply is still enforced. In production, attach a network policy for the AgentCore egress IPs instead.

> 🛑 **STOP** — Wait for **"go"** before executing.

**[EXECUTE AFTER "go"]**

```sql
USE ROLE ACCOUNTADMIN;

CREATE USER IF NOT EXISTS BTL_AGENTCORE_SVC
  TYPE = SERVICE
  DEFAULT_ROLE = BTL_MCP_ROLE
  DEFAULT_WAREHOUSE = BTL_WH
  COMMENT = 'Better Together Lakehouse: AgentCore Gateway outbound identity';
GRANT ROLE BTL_MCP_ROLE TO USER BTL_AGENTCORE_SVC;

CREATE AUTHENTICATION POLICY IF NOT EXISTS BTL_LAKEHOUSE.CURATED.BTL_AGENTCORE_AUTH_POLICY
  AUTHENTICATION_METHODS = ('PROGRAMMATIC_ACCESS_TOKEN')
  PAT_POLICY = ( NETWORK_POLICY_EVALUATION = ENFORCED_NOT_REQUIRED )
  COMMENT = 'Lab only: PAT without a mandatory network policy, for this service user';
-- UNSET first, so this block is safe to re-run (a user can hold only one authentication policy)
ALTER USER BTL_AGENTCORE_SVC UNSET AUTHENTICATION POLICY;
ALTER USER BTL_AGENTCORE_SVC SET AUTHENTICATION POLICY BTL_LAKEHOUSE.CURATED.BTL_AGENTCORE_AUTH_POLICY;
```

**SECRET** (Snowflake SQL: CoCo runs it in Snowflake only when the participant has CloudShell open in another tab; the token appears once. If the token already exists, CoCo uses `ROTATE PROGRAMMATIC ACCESS TOKEN BTL_AGENTCORE_PAT` instead):

```sql
ALTER USER BTL_AGENTCORE_SVC ADD PROGRAMMATIC ACCESS TOKEN BTL_AGENTCORE_PAT
  ROLE_RESTRICTION = 'BTL_MCP_ROLE'
  DAYS_TO_EXPIRY = 30
  COMMENT = 'Better Together Lakehouse: AgentCore Gateway outbound';
```

## ⏸ STOP — Store the PAT, then create the gateway in CloudShell (~4 min)

1. AWS console, same Region as the stack → **CloudShell**.
2. Get the lab scripts. CloudShell has `git`, and the repo is public:
   ```bash
   git clone --depth 1 https://github.com/sfc-gh-mlaw/btl_snowflake_aws_lakehouse.git btl && cd btl/mcp
   ```
   (Or **Actions** → **Upload file** with `mcp/put_secret.sh`, `mcp/agentcore/create_gateway.sh` and `mcp/agentcore/ask_gateway.py` from your copy of the repo. Uploaded files land in your home directory, so drop the `agentcore/` prefix in the commands below.)
3. Store the PAT in the secret the stack created, **`btl-lakehouse/agentcore-pat`** (stack output `AgentCorePatSecretName`). Paste it when prompted; input is hidden:
   ```bash
   bash put_secret.sh agentcore
   ```
4. **Get the gateway role ARN first.** The script needs it as its second argument, and stops with a usage error without it.
   - It's the stack output **`AgentCoreGatewayRoleArn`**, shaped like `arn:aws:iam::<aws_account_id>:role/btl-agentcore-gateway-role-<aws_region>`.
   - ⚠️ It is **not** the Snowflake IAM role from Phase 0 (`<iam_role_name>`, `btl-snowflake-lakehouse-role-<aws_region>`, stack output `SnowflakeRoleArn`). Both are IAM roles from the same stack, so they're easy to mix up.

   Read it into a variable in CloudShell:
   ```bash
   ROLE_ARN=$(aws cloudformation describe-stacks --stack-name btl-prework \
     --query "Stacks[0].Outputs[?OutputKey=='AgentCoreGatewayRoleArn'].OutputValue" --output text)
   echo "$ROLE_ARN"
   ```
   If it prints `None` or nothing, CloudShell is in a different Region from the stack, or the stack has another name. Switch Region, or replace `btl-prework` with your stack name, and run it again.
5. Create the gateway, using `mcp_server_url` from the common setup:
   ```bash
   bash agentcore/create_gateway.sh '<mcp_server_url>' "$ROLE_ARN"
   ```
   The script:
   - reads the PAT from Secrets Manager and stores it in AgentCore Identity (over stdin, never on the command line)
   - creates the gateway
   - adds the Snowflake MCP server as a target, which makes the Gateway run `tools/list` on it
   - removes everything it created if any step fails, so you can fix the cause and simply run it again
6. Ask the golden question through the gateway:
   ```bash
   python3 agentcore/ask_gateway.py '<gateway_url printed by the script>'
   ```

**Expected**:
- `tools/list` shows the `coffeerus_lakehouse_analyst` tool, prefixed with the target name.
- The answer has the same 8 origins, with a total of **$79,153.77 / 6,263 units**.

| Error | Fix |
|---|---|
| `usage: create_gateway.sh <mcp_server_url> <agentcore_gateway_role_arn>` | `$ROLE_ARN` is empty (new CloudShell session, or step 4 skipped). Run step 4, check `echo "$ROLE_ARN"`, then re-run |
| Target `FAILED`, "Authorization error"; `LOGIN_HISTORY` for `BTL_AGENTCORE_SVC` shows `INCOMING_REQUEST_BLOCKED` | The account network policy blocks the gateway. Do the **Network policy (branch B)** step below, then re-run `create_gateway.sh` (a failed run removes what it created) |
| Target `FAILED`, 401 from Snowflake | PAT pasted wrong or expired. `ALTER USER BTL_AGENTCORE_SVC ROTATE PROGRAMMATIC ACCESS TOKEN BTL_AGENTCORE_PAT;` (**SECRET**), then `bash put_secret.sh agentcore` and re-run `create_gateway.sh` |
| `The secret still holds the placeholder` | Run `bash put_secret.sh agentcore` first |
| Target `FAILED`, network policy | The service user isn't on `BTL_AGENTCORE_AUTH_POLICY`. Re-run the `ALTER USER ... SET AUTHENTICATION POLICY` |
| `ask_gateway.py` gets 403 | The CloudShell identity lacks `bedrock-agentcore:InvokeGateway` |
| `No CoffeeRUs agent tool found` | Target not READY yet. Wait, or run `aws bedrock-agentcore-control synchronize-gateway-targets` |

#### Network policy (branch B, only if the pre-flight found an account network policy)

1. After the first failed `create_gateway.sh` run, find the gateway's address:
   ```sql
   SELECT event_timestamp, client_ip, error_message
   FROM TABLE(SNOWFLAKE.INFORMATION_SCHEMA.LOGIN_HISTORY_BY_USER(USER_NAME => 'BTL_AGENTCORE_SVC',
        TIME_RANGE_START => DATEADD(minute, -30, CURRENT_TIMESTAMP())))
   ORDER BY event_timestamp DESC LIMIT 5;
   ```
2. With your administrator's OK, allow traffic **for the lab service user only**. AgentCore Gateway calls from a pool of **EC2 addresses in your Region**. In the dry run, three runs came from three different ranges (`34.208.0.0/12`, `44.224.0.0/11` and `16.148.0.0/16`, all EC2 us-west-2), so a single address won't hold. Look up the EC2 range for each `client_ip` you've seen in [`ip-ranges.json`](https://ip-ranges.amazonaws.com/ip-ranges.json) and list those ranges:
   ```sql
   CREATE NETWORK RULE IF NOT EXISTS BTL_LAKEHOUSE.CURATED.BTL_AGENTCORE_RULE
     TYPE = IPV4 MODE = INGRESS VALUE_LIST = ('<ec2_range_1>', '<ec2_range_2>')
     COMMENT = 'Better Together Lakehouse: AgentCore Gateway (EC2 ranges in this Region)';
   CREATE NETWORK POLICY IF NOT EXISTS BTL_AGENTCORE_NP
     ALLOWED_NETWORK_RULE_LIST = ('BTL_LAKEHOUSE.CURATED.BTL_AGENTCORE_RULE')
     COMMENT = 'Better Together Lakehouse: applies to BTL_AGENTCORE_SVC only';
   ALTER USER BTL_AGENTCORE_SVC SET NETWORK_POLICY = BTL_AGENTCORE_NP;
   ```
   - A user-level policy overrides the account policy for that user only.
   - What still protects it: the user can only sign in with its PAT, the PAT is restricted to `BTL_MCP_ROLE`, and it expires in 30 days.
3. Re-run `create_gateway.sh`. The PAT is still in Secrets Manager, so you don't need a new one.

> ⚠️ If the target still fails, `LOGIN_HISTORY` shows a new `client_ip`. Add its EC2 range with `ALTER NETWORK RULE BTL_LAKEHOUSE.CURATED.BTL_AGENTCORE_RULE SET VALUE_LIST = (...)`. In production, use AWS PrivateLink rather than public EC2 ranges.

---

### 📖 Prove Snowflake answered, under the MCP role

**[EXECUTE AFTER "go"]** (both branches)

```sql
SELECT start_time, user_name, role_name, LEFT(query_text, 100) AS query_text
FROM TABLE(BTL_LAKEHOUSE.INFORMATION_SCHEMA.QUERY_HISTORY(RESULT_LIMIT => 200))
WHERE role_name = 'BTL_MCP_ROLE' AND start_time > DATEADD(minute, -15, CURRENT_TIMESTAMP())
ORDER BY start_time DESC LIMIT 10;
```

**Expected**: the semantic view query that answered the AWS agent, run as `BTL_MCP_ROLE`, by you (Quick) or `BTL_AGENTCORE_SVC` (AgentCore).

> 💡 **Checkpoint** — Same number from AWS? Say **"go"** for the recap.

---

### Catch-up / time floor

If time is short, stop after the common setup. The MCP server is created and `DESCRIBE` shows its tool. The client connection steps above work as take-home.

---

**Phase 6 complete.** **When the participant says "go", READ `phases/phase_7_recap.md` and follow it exactly.**
