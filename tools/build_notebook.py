"""Build notebooks/btl_lakehouse_manual.ipynb from the lab phase files.

The notebook is the no-CoCo path through the lab. Its SQL comes verbatim from
.snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/*.md, so the two can't drift: re-run this
script after editing any phase file.

    python3 tools/build_notebook.py

Each block in PLAN is one of:
  run    a code cell that executes the phase SQL block with run()
  show   a markdown cell with the SQL to copy (conditional, secret or destructive),
         so "Run all" can never execute it
  note   a markdown cell with participant instructions (AWS console, Snowsight, CloudShell)
"""
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PHASES = ROOT / ".snowflake" / "cortex" / "skills" / "Snowflake_AWS_Lakehouse_Skill" / "phases"
OUT = ROOT / "notebooks" / "btl_lakehouse_manual.ipynb"

SQL_BLOCK = re.compile(r"^[ \t]*```sql\n(.*?)^[ \t]*```", re.S | re.M)


def sql_blocks(phase_file):
    text = (PHASES / phase_file).read_text()
    out = []
    for m in SQL_BLOCK.finditer(text):
        lines = m.group(1).rstrip().splitlines()
        indent = min((len(l) - len(l.lstrip()) for l in lines if l.strip()), default=0)
        out.append("\n".join(l[indent:] for l in lines))
    return out


_seen_ids = {}


def cell_id(text):
    # Stable across rebuilds: derived from the cell text, so an unchanged cell keeps its id
    base = hashlib.sha1(text.encode()).hexdigest()[:8]
    n = _seen_ids.get(base, 0)
    _seen_ids[base] = n + 1
    return base if n == 0 else hashlib.sha1(f"{base}:{n}".encode()).hexdigest()[:8]


def md(text):
    return {"cell_type": "markdown", "id": cell_id(text), "metadata": {}, "source": text.strip("\n").splitlines(keepends=True)}


def code(text, name=None):
    # "name" is the cell title Snowsight Workspaces show in the cell header
    meta = {"name": name} if name else {}
    return {"cell_type": "code", "id": cell_id(text), "execution_count": None, "metadata": meta,
            "outputs": [], "source": text.strip("\n").splitlines(keepends=True)}




def run_cell(sql, title, name):
    # Raw string literal: the SQL keeps its quotes, $$ bodies and backslashes as written.
    assert '"""' not in sql, title
    return code(f'# {title}\nrun(r"""\n{sql}\n""")', name)


def show_cell(sql, intro):
    return md(f"{intro}\n\n```sql\n{sql}\n```")


HELPER = r'''
import re
import pandas as pd
from snowflake.snowpark.context import get_active_session

session = get_active_session()

def _statements(sql):
    """Split a block into statements on ';' outside quotes, $$ bodies and comments."""
    out, buf, i, n = [], [], 0, len(sql)
    quote = None
    while i < n:
        ch, two = sql[i], sql[i:i + 2]
        if quote:
            buf.append(ch)
            if quote == "$$" and two == "$$":
                buf.append("$"); i += 2; quote = None; continue
            if quote in "'\"" and ch == quote:
                quote = None
        elif two == "--":
            j = sql.find("\n", i); j = n if j < 0 else j
            buf.append(sql[i:j]); i = j; continue
        elif two == "$$":
            buf.append("$$"); i += 2; quote = "$$"; continue
        elif ch in "'\"":
            quote = ch; buf.append(ch)
        elif ch == ";":
            stmt = "".join(buf).strip()
            if re.sub(r"--[^\n]*", "", stmt).strip():
                out.append(stmt)
            buf = []
        else:
            buf.append(ch)
        i += 1
    stmt = "".join(buf).strip()
    if re.sub(r"--[^\n]*", "", stmt).strip():
        out.append(stmt)
    return out

def run(block, show_rows=50):
    """Fill in LAB values, then run each statement in order in this session and show results."""
    sql = block
    for key, value in LAB.items():
        sql = sql.replace(f"<{key}>", value)
    left = sorted(set(re.findall(r"<([a-z_0-9]+)>", re.sub(r"--[^\n]*", "", sql))))
    if left:
        raise ValueError(f"Set these first in the LAB cell: {left}")
    # One cursor, one query per statement: RESULT_SCAN(LAST_QUERY_ID()) and SET variables
    # rely on that, and Snowpark DataFrames can run extra queries behind the scenes.
    cur = session.connection.cursor()
    for stmt in _statements(sql):
        first = re.sub(r"--[^\n]*\n", "", stmt).strip().splitlines()[0][:100]
        print(f"> {first}")
        cur.execute(stmt)
        if cur.description and not re.match(r"(?i)\s*(USE|SET)\b", re.sub(r"--[^\n]*\n", "", stmt)):
            display(pd.DataFrame(cur.fetchmany(show_rows), columns=[d[0] for d in cur.description]))
'''

LAB_CELL = r'''
# Paste the CloudFormation stack output CoCoLabValues between the quotes, unchanged.
COCO_LAB_VALUES = ""

# Only needed for Phase 6 branch A (AWS Quick): the Region of your Quick account
QUICK_REGION = "us-west-2"

# The public lab repo (HTTPS clone URL). Snowflake gets read-only access to it in the next section.
LAB_REPO_URL = "https://github.com/sfc-gh-mlaw/btl_snowflake_aws_lakehouse.git"

LAB = dict(pair.split("=", 1) for pair in COCO_LAB_VALUES.split())
LAB["quick_region"] = QUICK_REGION
LAB["lab_repo_url"] = LAB_REPO_URL
LAB["lab_repo_prefix"] = LAB_REPO_URL.removesuffix(".git")
expected = ["aws_account_id", "aws_region", "s3_bucket", "s3tables_bucket", "iam_role_name"]
missing = [k for k in expected if not LAB.get(k)]
if missing:
    raise ValueError(f"COCO_LAB_VALUES is missing {missing}. Copy the whole CoCoLabValues output.")
# Values are substituted into SQL, so allow only the characters AWS uses for these names
bad = {k: v for k, v in LAB.items() if not re.fullmatch(r"[A-Za-z0-9._:/-]+", v)}
if bad:
    raise ValueError(f"Unexpected characters in {sorted(bad)}")
LAB
'''


def build():
    p1, p2, p3, p4, p5, p6, p8 = (sql_blocks(f) for f in (
        "phase_1_connect.md", "phase_2_read_glue.md", "phase_3_write_s3tables.md",
        "phase_4_star_schema.md", "phase_5_semantic_agent.md", "phase_6_mcp.md", "phase_8_cleanup.md"))
    assert (len(p1), len(p2), len(p3), len(p4), len(p5), len(p6), len(p8)) == (3, 3, 2, 3, 3, 11, 1), \
        "Phase SQL blocks changed: update PLAN in tools/build_notebook.py"
    git_setup = (ROOT / "sql" / "git_repo_setup.sql").read_text().strip()

    cells = [
        md("""
# Snowflake x AWS Better Together for Lakehouse: manual notebook

The same 45-minute lab as the CoCo skill, for running yourself, cell by cell. One copy of the CoffeeRUs data lives in your AWS account as **Apache Iceberg**:
- Snowflake reads it in place from **AWS Glue**.
- Snowflake writes a star schema back to **Amazon S3** and **Amazon S3 Tables**.
- A **Cortex Agent** answers the golden question: *"What were Summer net revenue and units sold by bean origin?"* The expected answer is 8 origins, **$79,153.77** and **6,263** units.
- **AWS Quick** or **Amazon Bedrock AgentCore** asks the same question over a managed MCP server.

**Before you start**
- Deploy the pre-work stack (`aws/cloudformation/prework.yaml`) and keep its **Outputs** tab open.
- Run this notebook as a role that can create integrations and databases (the lab uses `ACCOUNTADMIN`).
- Steps marked **AWS console**, **Snowsight** or **CloudShell** are done outside the notebook.
- SQL shown in grey code boxes (not cells) is optional, secret-revealing or destructive: copy it into a cell only when that step applies to you.

*Generated from the lab phase files by `tools/build_notebook.py`. Don't edit by hand.*
"""),
        md("## Setup\n\nRun these two cells first. The second needs your stack output pasted in."),
        code(HELPER, "setup_1_run_helper"),
        code(LAB_CELL, "setup_2_lab_values"),
        md("""
### Read-only access to the lab repo (optional, about 1 min)

This connects Snowflake to the **public** lab repo on GitHub, read-only:
- `BTL_GIT_API` is an API integration that allows only this repo's URL, with no credentials.
- `BTL_LAB_REPO` is a Git repository object: a read-only copy of the repo's files inside Snowflake. Run `ALTER GIT REPOSITORY ... FETCH` to pick up updates.

Use it to browse the lab files (the CloudFormation template, scripts and this notebook) from Snowflake, and to create a Workspace from the repo: **Projects** » **Workspaces** » **From Git repository**, choose the repo URL and API integration `BTL_GIT_API`, with no credentials. If you already opened this notebook from a Git-backed Workspace, the integration exists and this cell just adds the repository object.
"""),
        run_cell(git_setup, "Setup: read-only Git access to the public lab repo", "setup_3_git_repo"),
        md("**Expected**: the `LIST` shows files such as `README.md`, `aws/cloudformation/prework.yaml` and `notebooks/btl_lakehouse_manual.ipynb` under `branches/main/`."),

        md("""
## Phase 1: Connect AWS Glue, Amazon S3 Tables and Amazon S3 (about 8 min)

Three Snowflake objects reach your AWS account through **one IAM role**:
- `BTL_GLUE_CAT_INT`: Iceberg REST catalog integration for AWS Glue
- `BTL_S3T_CAT_INT`: Iceberg REST catalog integration for Amazon S3 Tables (vended credentials)
- `BTL_EXT_VOL`: external volume where Snowflake writes its own Iceberg files

Each gets its own **external ID**, and the role's trust policy must list all three.
"""),
        run_cell(p1[0], "Phase 1: create the two catalog integrations and the external volume", "p1_1_create_integrations"),
        md("Read the values for the trust policy: Snowflake's IAM user ARN (the same for all three) and the three external IDs."),
        run_cell(p1[1], "Phase 1: trust values", "p1_2_trust_values"),
        md("""
### AWS console: paste the trust policy (about 2 min)

1. Build this JSON from the values above. Use the IAM user ARN, and all **three** external IDs:
   ```json
   {
     "Version": "2012-10-17",
     "Statement": [{
       "Effect": "Allow",
       "Principal": { "AWS": "<iam_user_arn>" },
       "Action": "sts:AssumeRole",
       "Condition": { "StringEquals": { "sts:ExternalId": [
         "<glue_external_id>", "<s3tables_external_id>", "<ext_vol_external_id>" ] } }
     }]
   }
   ```
2. **IAM** → **Roles** → your `iam_role_name` → **Trust relationships** → **Edit trust policy**. Replace the placeholder with this JSON → **Update policy**.

Never use `"Principal": {"AWS": "*"}` or remove the `sts:ExternalId` condition. Don't run a stack update after this step: it would reset the trust policy. Wait about 10 seconds, then verify:
"""),
        run_cell(p1[2], "Phase 1: verify all three connections", "p1_3_verify_connections"),
        md("**Expected**: all three show `\"success\": true`. If one fails with `sts:AssumeRole`, check that the trust policy has all three external IDs."),

        md("""
## Phase 2: Read the AWS Glue tables in place (about 5 min)

A **catalog-linked database** mirrors the Glue catalog: Snowflake discovers the namespaces and Iceberg tables and reads the Parquet files where they are. Nothing is copied. This one is read-only (`ALLOWED_WRITE_OPERATIONS = NONE`).
"""),
        run_cell(p2[0], "Phase 2: warehouse + read-only catalog-linked database over Glue", "p2_1_glue_linked_db"),
        md("Wait about 30 seconds for the first sync, then list the discovered tables. Expect 5: `bean_sales_transactions`, `calendar`, `coffee_catalog`, `customer_demographics`, `customer_engagement`."),
        run_cell(p2[1], "Phase 2: discovered tables", "p2_2_discovered_tables"),
        run_cell(p2[2], "Phase 2: zero-copy proof", "p2_3_zero_copy_proof"),
        md("**Expected**: 1,000 rows in each table, and 8 origins in the sales summary."),

        md("""
## Phase 3: Connect Amazon S3 Tables for writing (about 2 min)

Create a **writable** catalog-linked database over your S3 table bucket (`ALLOWED_WRITE_OPERATIONS = ALL`). It reuses `BTL_S3T_CAT_INT`, so the trust from Phase 1 still applies and no new IAM step is needed.
"""),
        run_cell(p3[0], "Phase 3: writable catalog-linked database over S3 Tables", "p3_1_s3tables_linked_db"),
        md("In a writable catalog-linked database, `CREATE SCHEMA` creates the **namespace in your table bucket**."),
        run_cell(p3[1], "Phase 3: create the coffeerus_gold namespace in S3 Tables", "p3_2_gold_namespace"),
        md("**Expected**: write operations `ALL`, schema `coffeerus_gold` listed, and no `failureDetails`."),

        md("""
## Phase 4: Build the star schema as Iceberg (about 9 min)

- **Dimensions**: Snowflake-managed Iceberg (`CATALOG = 'SNOWFLAKE'`). The files land in your S3 bucket under `iceberg/managed/`.
- **Fact and gold tables**: Iceberg in Amazon S3 Tables, through `BTL_GOLD_CLD`. S3 Tables doesn't support CTAS, so it's `CREATE` then `INSERT`. Each insert loads only into an empty table, so the cell is safe to re-run.
"""),
        run_cell(p4[0], "Phase 4 step A: Snowflake-managed Iceberg dimensions", "p4_1_dims_managed_iceberg"),
        md("**Expected**: `DIM_COFFEE` 178, `DIM_CUSTOMER` 6, `DIM_DATE` 31."),
        run_cell(p4[1], "Phase 4 step B: fact and gold tables in Amazon S3 Tables", "p4_2_fact_gold_s3tables"),
        md("**Expected**: fact 1,000, gold 32. The golden query shows 8 origins, led by Jamaica 15,392.22 / 1,049."),
        show_cell(p4[2], """
### AWS console: Athena reads what Snowflake wrote (about 1 min)

**Athena** → workgroup **`btl-lakehouse`** → **Query editor** → data source **AwsDataCatalog**, catalog **`s3tablescatalog/<s3tables_bucket>`**, database **`coffeerus_gold`**. Replace `<s3tables_bucket>`, then run in Athena:"""),
        md("**Expected**: the same 8 rows. If `s3tablescatalog` isn't listed, turn on the integration in **S3** → **Table buckets**. This check doesn't affect Snowflake."),

        md("""
## Phase 5: Semantic view and Cortex Agent (about 7 min)

The semantic view gives the agent the business meaning: *season* is the campaign attribute on each sale, not a date calculation. A thin view, `FACT_BEAN_SALES_V`, renames the S3 Tables columns because Cortex Analyst needs unquoted names. The golden question is a **verified query**.
"""),
        run_cell(p5[0], "Phase 5: view + semantic view + direct query", "p5_1_semantic_view"),
        run_cell(p5[1], "Phase 5: Cortex Agent + ask the golden question", "p5_2_agent_golden_question"),
        md("The `tool_result` row holds the agent's full result set. It must match the pass gate below row for row."),
        run_cell(p5[2], "Phase 5: pass gate (plain SQL over the Glue raw table)", "p5_3_pass_gate"),
        md("**Pass**: the agent's 8 rows equal this SQL, with a total of **79,153.77 / 6,263**."),

        md("""
## Phase 6: One governed MCP tool for every AWS agent (about 7 min)

A **Snowflake-managed MCP server** exposes the agent as one tool. A dedicated role, `BTL_MCP_ROLE`, can run only that tool.
"""),
        run_cell(p6[0], "Phase 6: MCP server + BTL_MCP_ROLE + server URL", "p6_1_mcp_server"),
        md("Keep `account_host` and `mcp_server_url` from the last result. Then check whether your account has a network policy:"),
        run_cell(p6[1], "Phase 6: pre-flight, account network policy", "p6_2_network_policy_check"),
        md("""
If `value` is empty, skip any **Network policy** step below. If it names a policy, Quick and AgentCore calls (from AWS public IPs) will be blocked until you add the scoped exception for your branch, with your administrator's OK.

Now choose **one** branch: **A, AWS Quick** or **B, AgentCore**.

---

### Branch A: AWS Quick (OAuth, you sign in as yourself)

Quick has no scope field, so the session uses your **default role**, which must be `BTL_MCP_ROLE`. The next cell creates the OAuth integration and shows your current default role.
"""),
        run_cell(p6[2], "Phase 6 branch A: OAuth integration for Quick", "p6a_1_quick_oauth"),
        show_cell("SET btl_me = CURRENT_USER();\nALTER USER IDENTIFIER($btl_me) SET DEFAULT_ROLE = BTL_MCP_ROLE;",
                  "If `default_role` isn't `BTL_MCP_ROLE`, note its current value (cleanup restores it), then run this in a new cell:"),
        show_cell(p6[3], "**Secret, Snowflake SQL**: copy this into a **new notebook cell** wrapped in `run(r\"\"\" ... \"\"\")`, or into a Snowsight SQL worksheet. **Don't paste it into CloudShell.** Run it when CloudShell is open in another tab, ready for `put_secret.sh`. Use a client secret that contains **no `+`**: Quick would send it as a space."),
        md("""
**CloudShell** (bash): get the scripts with `git clone --depth 1 https://github.com/sfc-gh-mlaw/btl_snowflake_aws_lakehouse.git btl && cd btl/mcp` (or upload `mcp/put_secret.sh`), run `bash put_secret.sh quick`, and paste the client ID and the `+`-free secret. They go to Secrets Manager → `btl-lakehouse/quick-oauth`.

**Quick console** → **Connectors** → **Create for your team** → **Model Context Protocol (MCP)**:
1. Name `CoffeeRUs Lakehouse`. **MCP server endpoint**: `mcp_server_url`. Public network → **Next**.
2. **User authentication (OAuth)**. Copy the client ID and secret from Secrets Manager → `btl-lakehouse/quick-oauth` → **Retrieve secret value**.
   - **Authorization URL**: `https://<account_host>/oauth/authorize`
   - **Token URL**: `https://<account_host>/oauth/token-request`
   - **Redirect URL**: keep Quick's value (`https://<quick_region>.quicksight.aws.amazon.com/sn/oauthcallback`)
3. **Create and continue**, sign in to Snowflake, allow access, turn on `coffeerus_lakehouse_analyst`, and ask the golden question.

If the sign-in works but Quick reports `invalid_client`, the account network policy is most likely blocking Quick's token request. That isn't logged in `LOGIN_HISTORY`.
"""),
        show_cell(p6[4], "**Network policy (branch A, only if the pre-flight found one, with your administrator's OK)**. It applies only to `BTL_QUICK_OAUTH` traffic, because user-level policies don't apply to OAuth token requests:"),
        show_cell(p6[5], "After a successful question, list the addresses Quick used, to narrow the rule later:"),
        md("""
---

### Branch B: Amazon Bedrock AgentCore Gateway (service user + PAT, from CloudShell)

The gateway calls Snowflake with a **programmatic access token** for a dedicated service user, restricted to `BTL_MCP_ROLE` and valid for 30 days, the length of a Snowflake trial account. You call the gateway with your AWS IAM identity.
"""),
        run_cell(p6[6], "Phase 6 branch B: service user + authentication policy", "p6b_1_agentcore_service_user"),
        show_cell(p6[7], "**Secret, Snowflake SQL**: copy this into a **new notebook cell** wrapped in `run(r\"\"\" ... \"\"\")`, or into a Snowsight SQL worksheet. **Don't paste it into CloudShell.** The token is shown once, so have CloudShell open in another tab, ready for `bash put_secret.sh agentcore`. If the token already exists, use `ALTER USER BTL_AGENTCORE_SVC ROTATE PROGRAMMATIC ACCESS TOKEN BTL_AGENTCORE_PAT;` instead."),
        md("""
**CloudShell** (bash only, no SQL here). Get the scripts, store the PAT, read the gateway role ARN, then create the gateway:
```bash
git clone --depth 1 https://github.com/sfc-gh-mlaw/btl_snowflake_aws_lakehouse.git btl && cd btl/mcp
bash put_secret.sh agentcore          # paste the PAT (hidden)
ROLE_ARN=$(aws cloudformation describe-stacks --stack-name btl-prework \\
  --query "Stacks[0].Outputs[?OutputKey=='AgentCoreGatewayRoleArn'].OutputValue" --output text)
echo "$ROLE_ARN"                      # must be arn:aws:iam::...:role/btl-agentcore-gateway-role-<region>
bash agentcore/create_gateway.sh '<mcp_server_url>' "$ROLE_ARN"
python3 agentcore/ask_gateway.py '<gateway_url printed by the script>'
```
`ROLE_ARN` is the stack output `AgentCoreGatewayRoleArn`, **not** the Snowflake IAM role from Phase 0 (`btl-snowflake-lakehouse-role-<region>`). Without it the script stops with a usage error. If `echo` prints `None` or nothing, CloudShell is in a different Region from the stack, or your stack isn't named `btl-prework`.
If you upload the three files instead of cloning, they land in your home directory: drop the `agentcore/` prefix.
If any step fails, the script removes what it created, so fix the cause and run it again.
"""),
        show_cell(p6[8], "**Network policy (branch B, only if the pre-flight found one)**. After a failed `create_gateway.sh` run, find the gateway's address:"),
        show_cell(p6[9], "Look up the **EC2** range for each `client_ip` in [ip-ranges.json](https://ip-ranges.amazonaws.com/ip-ranges.json) (the gateway uses several), then, with your administrator's OK:"),
        md("---\n\n### Both branches: prove Snowflake answered under the MCP role"),
        run_cell(p6[10], "Phase 6: queries run as BTL_MCP_ROLE in the last 15 minutes", "p6_3_prove_mcp_role"),
        md("**Expected**: the semantic view query that answered your AWS agent, run as `BTL_MCP_ROLE`, with the same 8 origins and **$79,153.77 / 6,263**."),

        md("""
## Recap

- **One copy** of the data, as Iceberg in your AWS account, cataloged by AWS Glue and Amazon S3 Tables.
- **Snowflake Horizon Catalog** federates both: read in place from Glue, write back to S3 and S3 Tables.
- **Athena** reads the same tables Snowflake wrote, with no export.
- **One governed answer**: the agent, the semantic view and plain SQL agree to the cent, and AWS agents get it through MCP under a least-privilege role.
"""),
        show_cell(p8[0], """
## Cleanup (after the lab, destructive)

Copy this into a cell only when you're done. It drops the Snowflake objects in dependency order. Dropping the S3 Tables tables through `BTL_GOLD_CLD` deletes them in AWS too. If branch A changed your default role, restore it first with `ALTER USER IDENTIFIER($btl_me) SET DEFAULT_ROLE = <original>;`. Then delete the Quick connector or the AgentCore gateway, and finally the CloudFormation stack, which also removes the two secrets."""),
    ]

    nb = {
        "cells": cells,
        "metadata": {
            "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
            "language_info": {"codemirror_mode": {"name": "ipython", "version": 3}, "file_extension": ".py",
                              "mimetype": "text/x-python", "name": "python", "nbconvert_exporter": "python",
                              "pygments_lexer": "ipython3", "version": "3.11.0"},
        },
        "nbformat": 4,
        "nbformat_minor": 5,
    }
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text(json.dumps(nb, indent=1, ensure_ascii=False) + "\n")
    runs = sum(1 for c in cells if c["cell_type"] == "code") - 2
    print(f"{OUT.relative_to(ROOT)}: {len(cells)} cells, {runs} runnable lab cells")


if __name__ == "__main__":
    build()
