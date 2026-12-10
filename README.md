# Snowflake x AWS Better Together for Lakehouse

<!--
GO-PUBLIC CHECKLIST (hidden comment, not shown on GitHub). The repo is public; Step 1 Option A
(Workspace from Git with BTL_GIT_API) was confirmed working. Still open:
0. The skill moved to .snowflake/cortex/skills/ so a Git workspace includes it. In the workspace, pull,
   open CoCo there and type / : Snowflake_AWS_Lakehouse_Skill should be listed. If not, Step 2 needs the upload route.
1. In CoCo in Snowsight, ask it to `git clone` this repo. The 403 in the Step 1 note comes from the
   Snowsight CoCo sandbox blocking github.com, not from the repo being private, so expect it to stay.
   Only if the clone now succeeds, delete the "Running CoCo in Snowsight?" note and the GIF caption.
The stack's data no longer depends on this repo: DataBaseUrl defaults to the public bucket
s3://sfquickstarts/vhol_snow_aws_workshop/lakehouse/ (5 CSVs, flat). If the CSVs in DataFiles/ change,
upload the new ones there too. The Athena script is embedded in prework.yaml by tools/build_prework.py.
-->

[![Snowflake x AWS Better Together for Lakehouse: the lab architecture, step by step](architecture/reference-architecture.png)](architecture/reference-architecture.html)

*Interactive diagram: open [`architecture/reference-architecture.html`](architecture/reference-architecture.html) in a browser. **1 · The challenge** shows today's copy-per-engine pattern; **2 · The lab, step by step** builds the lab one phase at a time. Press **Next ▶**, or click any component for details. For slides, [`architecture/reference-architecture-layered.png`](architecture/reference-architecture-layered.png) shows the same lab as four layers (storage, catalog, answer, act), AWS on the left and Snowflake on the right; [`reference-architecture-layered.html`](architecture/reference-architecture-layered.html) is its interactive version.*

## Overview

> AI is only as useful as the data it can access. This year, AWS launched Open Data Interoperability, a new category within the AWS Data Competency, that recognizes software and solutions that keep a customer's data open, portable, and usable in place. That means one open copy in formats like Apache Iceberg™, reachable by any compatible engine or AI agent, and governed wherever it's used, with no lock-in. Snowflake is among the AWS partners whose input helped build this category, contributing to how customers find Data Competency Partners that deliver on these principles.
>
> — [Snowflake and AWS: Building the Agentic Enterprise](https://www.snowflake.com/en/blog/snowflake-aws-reinvent-2026-agentic-enterprise/), Snowflake blog, December 2026

### Snowflake and AWS: Better Together

Partnership milestones announced at [AWS re:Invent 2026](https://www.snowflake.com/en/blog/snowflake-aws-reinvent-2026-agentic-enterprise/):

- Snowflake won numerous AWS Partner Awards, including **Data Technology Partner of the Year - Global** (formerly Data and Analytics) for the **fourth consecutive year**.
- Snowflake is recognized among the partners in the new [**Open Data Interoperability** category](https://aws.amazon.com/blogs/apn/new-categories-and-benefits-for-aws-data-competency-partners/) within the AWS Data Competency Program. AWS describes the category as solutions that *"keep customer data open and under customer control, letting multiple analytics engines and AI agents work on a single shared copy, without moving or duplicating data."*

### What this lab shows

This lab puts that definition into practice. In 45 minutes you build each part of it yourself, on one copy of the data in your own AWS account:

| Open Data Interoperability means… | In this lab |
|---|---|
| **Open data under customer control** | The CoffeeRUs data lives as Apache Iceberg in your S3 bucket and your S3 table bucket, catalogued by AWS Glue and Amazon S3 Tables (pre-work, Phase 1) |
| **No moving or duplicating data** | Snowflake reads the Glue tables in place through a catalog-linked database: nothing is loaded or copied (Phase 2) |
| **Multiple engines on a single shared copy** | Snowflake writes a star schema back as Iceberg, and Athena queries the same S3 Tables tables Snowflake just wrote (Phases 3–4) |
| **Governed, consistent answers** | A semantic view and a Cortex Agent must return exactly the same answer as plain SQL over the raw Glue layer, to the cent (Phase 5) |
| **AI agents on the same data** | AWS Quick or Amazon Bedrock AgentCore asks the same question through a Snowflake-managed MCP server, under one least-privilege role (Phase 6) |

### The problem it solves

Most AWS customers keep the same data in several places: files in S3 for Athena, an extract for SageMaker, a copy loaded into the warehouse. Every copy needs a pipeline and its own permissions, the numbers drift, and AI agents work from whichever copy they were given. Apache Iceberg on Amazon S3, catalogued by **AWS Glue** and **Amazon S3 Tables** and federated into **Snowflake Horizon Catalog**, gives one copy of the data that every engine can read and write.

In this 45-minute hands-on lab, a CloudFormation stack prepares the CoffeeRUs dataset as Iceberg tables in Glue before the session. Snowflake reads them zero-copy through a catalog-linked database, and writes a star schema back as **Snowflake-managed Iceberg in your own bucket** and as **Iceberg tables in Amazon S3 Tables**, which Athena queries immediately. A semantic view and Cortex Agent must then return the same answer as plain SQL. Finally, **AWS Quick** or **Amazon Bedrock AgentCore** asks the same question through a **Snowflake-managed MCP server**.

### Prerequisites

- A [Snowflake account](https://signup.snowflake.com/) on AWS with ACCOUNTADMIN access, ideally in the same Region as your AWS resources
- An AWS account where you can deploy a CloudFormation stack that creates IAM resources
- For the last phase, one of: **AWS Quick Enterprise**, or **Amazon Bedrock AgentCore** with **AWS CloudShell**
- **Your own accounts.** Every value in the lab comes from your Snowflake account and your stack outputs.

### What You Will Learn

- Creating Iceberg REST catalog integrations for **AWS Glue** and **Amazon S3 Tables**, and an external volume, behind one IAM role and one trust policy
- Creating a catalog-linked database over Glue for zero-copy reads, and when to make it **writable** (Glue supports Snowflake writes too)
- Creating a **writable** catalog-linked database over S3 Tables
- Writing **Snowflake-managed Iceberg** tables into your S3 bucket, and Iceberg tables into S3 Tables with `CREATE` + `INSERT`
- Proving consistency: a semantic view and Cortex Agent answer must match SQL over the raw layer
- Serving the agent to AWS through a **managed MCP server**, scoped to one least-privilege role

### What You Will Build

| Layer | Objects | Home |
|-------|---------|------|
| Raw | 5 Iceberg tables in Glue database `coffeerus_raw` (created by the pre-work stack) | `s3://<your-bucket>/iceberg/raw/` |
| Connect | `BTL_GLUE_CAT_INT`, `BTL_S3T_CAT_INT`, `BTL_EXT_VOL` | Snowflake |
| Read path | `BTL_RAW_CLD` (over Glue; read-only by choice, writable if you allow it) | Snowflake |
| Write path | `BTL_GOLD_CLD` (writable, over S3 Tables) | Snowflake |
| Dimensions | `DIM_COFFEE`, `DIM_CUSTOMER`, `DIM_DATE` (Snowflake-managed Iceberg) | `s3://<your-bucket>/iceberg/managed/` |
| Fact + gold | `fact_bean_sales`, `gold_sales_by_origin_season` | Amazon S3 Tables namespace `coffeerus_gold` |
| AI | `BTL_SALES_SV` (semantic view), `BTL_LAKEHOUSE_AGENT` (Cortex Agent) | Snowflake |
| Act | `BTL_LAKEHOUSE_MCP`, `BTL_MCP_ROLE`, and a Quick connector or an AgentCore Gateway | Snowflake + AWS |

---

## The Golden Question

Asked of the Cortex Agent in Phase 5, and again from AWS Quick or AgentCore in Phase 6:

> **"What were Summer net revenue and units sold by bean origin?"**

**Expected:** 8 origins, **$79,153.77** and **6,263** units. Top three: Jamaica 15,392.22 / 1,049 · Brazil 14,257.84 / 870 · Colombia 10,808.05 / 735. Phase 5 passes only if the agent matches plain SQL over the Glue raw layer, to the cent.

Once it passes, try these follow-ups. The expected values come from plain SQL over `BTL_RAW_CLD`:

| Ask | Expected (from SQL) |
|---|---|
| What was Summer net revenue by sales channel? | retail 25,875.95 · website 24,873.85 · mobile 21,251.64 · wholesale 7,152.33 |
| Which season had the highest net revenue? | Summer 79,153.77, then Winter 58,038.50, Spring 41,817.94, Fall 31,682.17 |

---

## How to Run This Lab

This lab is designed to be delivered through **[Cortex Code (CoCo)](https://docs.snowflake.com/en/user-guide/cortex-code/cortex-code)**. CoCo explains every concept before executing SQL, pauses for your acknowledgement at each step, and guides you through the AWS console steps. Nothing executes without a "go".

### Step 0: Deploy the Pre-work Stack (before the session, ~10 min)

1. In the AWS console, open **CloudFormation** → **Create stack** → **With new resources**, and upload [`aws/cloudformation/prework.yaml`](aws/cloudformation/prework.yaml). Name the stack `btl-prework`.

   ![Create the pre-work stack in the CloudFormation console: Create stack, Upload a template file, choose prework.yaml](architecture/cloudformation-create-stack.gif)

2. Parameters:
   - **DataBaseUrl**: leave the default. It points to the lab's public data files, `s3://sfquickstarts/vhol_snow_aws_workshop/lakehouse/`.
   - **Turn on S3 Tables integration with AWS analytics services?**: `enable`, or `already enabled` if **S3** → **Table buckets** already shows it as enabled in this Region.
3. Acknowledge IAM resource creation and create the stack.

   When it shows `CREATE_COMPLETE`, keep its **Outputs** tab open: you'll paste **`CoCoLabValues`** into CoCo, and **`RawRowCounts`** should show `1000` for each of the 5 tables.

   ![The btl-prework stack at CREATE_COMPLETE, with its Outputs tab: CoCoLabValues, RawRowCounts and the Phase 6 secret names](architecture/cloudformation-stack-outputs.gif)

The stack creates the S3 bucket, copies in the 5 CoffeeRUs CSVs, and turns them into 5 Iceberg tables in the Glue database `coffeerus_raw` with Athena. It also creates the S3 table bucket, an Athena workgroup, the IAM roles, and two AWS Secrets Manager secrets that Phase 6 fills in.

**Manual data load** (only if `RawRowCounts` says `not seeded`, because `DataBaseUrl` was left empty):
1. Upload each CSV from `DataFiles/` (or from the public bucket above) to `s3://<S3Bucket>/raw/<file name without .csv>/`, using the stack output `S3Bucket`.
2. In **Athena**, workgroup `btl-lakehouse`, run [`aws/athena_load_raw_iceberg.sql`](aws/athena_load_raw_iceberg.sql) one statement at a time, with `<s3_bucket>` replaced. The last query shows 1,000 rows for each table.

### Step 1: Clone or Download This Repo

> **Running CoCo in Snowsight?** Don't ask CoCo to `git clone` the repo. The CoCo sandbox in Snowsight blocks outbound connections to github.com, so the clone fails with `403 egress to this host is not allowed`. Use one of the options below instead.

![Create a workspace from a Git repository in Snowsight](architecture/snowsight-git-workspace.gif)

*The recording uses another lab's repo; the steps are the same for this one. It creates the API integration from the dialog's **+ API Integration** button, which works as well as the SQL in step 1 below.*

**Option A: Snowsight workspace from Git (recommended for Snowsight)**

1. Run this once as `ACCOUNTADMIN`, or ask your admin to. It lets Snowflake read the public repo, with no credentials:

   ```sql
   CREATE API INTEGRATION IF NOT EXISTS BTL_GIT_API
     API_PROVIDER = git_https_api
     API_ALLOWED_PREFIXES = ('https://github.com/sfc-gh-mlaw/btl_snowflake_aws_lakehouse')
     ALLOWED_AUTHENTICATION_SECRETS = none
     ENABLED = TRUE;

   -- If BTL_GIT_API already exists in your account, make sure it allows this repo:
   ALTER API INTEGRATION BTL_GIT_API
     SET API_ALLOWED_PREFIXES = ('https://github.com/sfc-gh-mlaw/btl_snowflake_aws_lakehouse');
   ```

2. In Snowsight, go to **Projects » Workspaces**, open the **Workspaces** menu and select **From Git repository**.
3. Paste `https://github.com/sfc-gh-mlaw/btl_snowflake_aws_lakehouse` as the **Repository URL**.
4. Select `BTL_GIT_API` as the **API Integration**, choose **Public repository** as the authentication method, and select **Create**.

Snowflake clones the repo into your workspace, so CoCo can read the skill, the notebook and the `DataFiles/` from there. Reference: [Integrate workspaces with a Git repository](https://docs.snowflake.com/en/user-guide/ui-snowsight/workspaces-git).

**Option B: Clone locally (CoCo Desktop / CLI)**

```bash
git clone https://github.com/sfc-gh-mlaw/btl_snowflake_aws_lakehouse.git
```

**Option C: Download a ZIP** from the green **Code** button, unzip it, and upload the files to your workspace.

### Step 2: Load the Skill in CoCo

**Snowsight, workspace from Git (Option A)**: the skill is already in your workspace, at `.snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/`. That's the folder CoCo in Snowsight reads personal skills from, so there's nothing to upload.
1. Open the workspace you created in Step 1, then open **Cortex Code (CoCo)** from that workspace. Personal skills work only in the workspace that holds them.
2. Type **/** in the message box and check that `Snowflake_AWS_Lakehouse_Skill` is listed.

**Snowsight, from a ZIP (Option C)**: in your workspace, select **Upload Skill Folder(s)** and choose `.snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill` from the unzipped repo. On a Mac, press **Cmd+Shift+.** in the file picker to show the hidden `.snowflake` folder. Then open CoCo from that workspace and check **/** as above.

**CoCo Desktop / CLI (Option B)**: copy or symlink the skill into your skills directory, then start a new session:

```bash
ln -s "$PWD/btl_snowflake_aws_lakehouse/.snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill" ~/.snowflake/cortex/skills/
```

### Step 3: Start the Lab

Type **"better together lakehouse"** in CoCo, paste your `CoCoLabValues`, and say **"go"** to begin.

| Phase | What Happens | Clock |
|-------|-------------|-----------|
| 0 | The story; paste your stack outputs | 0-3 min |
| 1 | Glue + S3 Tables catalog integrations, external volume, one IAM trust, verification | 3-11 min |
| 2 | Catalog-linked database over Glue (read-only by choice) + zero-copy validation | 11-16 min |
| 3 | Writable catalog-linked database over S3 Tables | 16-18 min |
| 4 | Managed Iceberg dims, fact + gold in S3 Tables, cross-architecture query, Athena check | 18-27 min |
| 5 | **Consistency check**: semantic view + Cortex Agent must match SQL (required) | 27-34 min |
| 6 | Managed MCP server; AWS Quick **or** AgentCore asks the golden question | 34-43 min |
| 7 | Recap | 43-45 min |
| 8 | Cleanup | after the session |

**Total time: 45 minutes**, plus about 10 minutes of pre-work. Running late? Say **"catch up"** and CoCo runs the current phase's SQL in one turn.

**No CoCo?** Upload [`notebooks/btl_lakehouse_manual.ipynb`](notebooks/btl_lakehouse_manual.ipynb) to a Snowsight Workspace, paste your `CoCoLabValues` into its setup cell and run the cells in order, or use the [Manual Walkthrough](#manual-walkthrough) below.

---

## Repo Layout

```
.snowflake/cortex/skills/        CoCo skill Snowflake_AWS_Lakehouse_Skill: SKILL.md (execution contract) + phases/0-8
DataFiles/                       5 CoffeeRUs CSVs (1,000 rows each)
aws/                             Pre-work CloudFormation stack, Athena load script, trust policy template
mcp/                             CloudShell scripts: put_secret.sh (Secrets Manager), agentcore/ (Gateway)
notebooks/                       Self-service notebook, generated from the phase files
sql/                             manual_walkthrough.sql (every SQL block, generated) + git_repo_setup.sql
tools/                           Generators for the notebook, the SQL walkthrough and the stack's embedded Athena script
architecture/                    Interactive diagram + README image, layered diagram for the deck (HTML + PNG), CloudFormation (create stack, outputs) and Snowsight Git workspace GIFs, Athena, agent (CoWork) and CloudShell screenshots
deck/arch.json                   One spec for the deck slide and both diagrams (built with the nice-deck skill)
extras/                          Optional follow-ons after the lab
```

---

## Manual Walkthrough

If you prefer to run the lab in a Snowsight SQL worksheet, the key steps are below. Replace each `<placeholder>` with the value from your `CoCoLabValues`. Every SQL block, in order, is in [`sql/manual_walkthrough.sql`](sql/manual_walkthrough.sql), and the phase files in `.snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/` explain each one.

### Step 1: Integrations and external volume

```sql
USE ROLE ACCOUNTADMIN;

CREATE CATALOG INTEGRATION IF NOT EXISTS BTL_GLUE_CAT_INT
  CATALOG_SOURCE = ICEBERG_REST
  TABLE_FORMAT = ICEBERG
  CATALOG_NAMESPACE = 'coffeerus_raw'
  REST_CONFIG = (
    CATALOG_URI = 'https://glue.<aws_region>.amazonaws.com/iceberg'
    CATALOG_API_TYPE = AWS_GLUE
    CATALOG_NAME = '<aws_account_id>'
    ACCESS_DELEGATION_MODE = EXTERNAL_VOLUME_CREDENTIALS )
  REST_AUTHENTICATION = (
    TYPE = SIGV4
    SIGV4_IAM_ROLE = 'arn:aws:iam::<aws_account_id>:role/<iam_role_name>'
    SIGV4_SIGNING_REGION = '<aws_region>' )
  ENABLED = TRUE;

CREATE CATALOG INTEGRATION IF NOT EXISTS BTL_S3T_CAT_INT
  CATALOG_SOURCE = ICEBERG_REST
  TABLE_FORMAT = ICEBERG
  REST_CONFIG = (
    CATALOG_URI = 'https://s3tables.<aws_region>.amazonaws.com/iceberg'
    CATALOG_API_TYPE = AWS_S3TABLES
    CATALOG_NAME = 'arn:aws:s3tables:<aws_region>:<aws_account_id>:bucket/<s3tables_bucket>'
    ACCESS_DELEGATION_MODE = VENDED_CREDENTIALS )
  REST_AUTHENTICATION = (
    TYPE = SIGV4
    SIGV4_IAM_ROLE = 'arn:aws:iam::<aws_account_id>:role/<iam_role_name>'
    SIGV4_SIGNING_REGION = '<aws_region>' )
  ENABLED = TRUE;

CREATE EXTERNAL VOLUME IF NOT EXISTS BTL_EXT_VOL
  STORAGE_LOCATIONS = ((
    NAME = 'btl-s3'
    STORAGE_PROVIDER = 'S3'
    STORAGE_BASE_URL = 's3://<s3_bucket>/iceberg/'
    STORAGE_AWS_ROLE_ARN = 'arn:aws:iam::<aws_account_id>:role/<iam_role_name>' ))
  ALLOW_WRITES = TRUE;
```

### Step 2: Complete the IAM trust (once)

```sql
DESC CATALOG INTEGRATION BTL_GLUE_CAT_INT;   -- IAM user ARN + external ID
DESC CATALOG INTEGRATION BTL_S3T_CAT_INT;    -- IAM user ARN + external ID
DESC EXTERNAL VOLUME BTL_EXT_VOL;            -- STORAGE_LOCATION_1: STORAGE_AWS_IAM_USER_ARN, STORAGE_AWS_EXTERNAL_ID
```

Fill [`aws/trust_policy_template.json`](aws/trust_policy_template.json) with those values and set it as the trust policy of the stack's IAM role. Then verify:

```sql
SELECT SYSTEM$VERIFY_CATALOG_INTEGRATION('BTL_GLUE_CAT_INT');
SELECT SYSTEM$VERIFY_CATALOG_INTEGRATION('BTL_S3T_CAT_INT');
SELECT SYSTEM$VERIFY_EXTERNAL_VOLUME('BTL_EXT_VOL');
```

> Don't `CREATE OR REPLACE` these three objects afterwards: replacing one issues a new external ID and breaks the trust.

### Step 3: Catalog-linked database over Glue (read-only by choice)

Glue catalog-linked databases support writes as well as reads. This lab links the AWS team's raw layer read-only (`ALLOWED_WRITE_OPERATIONS = NONE`) so nothing in Snowflake can change or drop it, and does its Snowflake writes into S3 Tables in Step 4. To write to Glue from Snowflake too, see **Bidirectional Glue** in [`extras/`](extras/README.md).

```sql
CREATE WAREHOUSE IF NOT EXISTS BTL_WH
  WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE;

CREATE DATABASE IF NOT EXISTS BTL_RAW_CLD
  LINKED_CATALOG = (
    CATALOG = 'BTL_GLUE_CAT_INT',
    ALLOWED_NAMESPACES = ('coffeerus_raw'),
    ALLOWED_WRITE_OPERATIONS = NONE )
  EXTERNAL_VOLUME = 'BTL_EXT_VOL';

SHOW ICEBERG TABLES IN DATABASE BTL_RAW_CLD;   -- 5 tables
SELECT COUNT(*) FROM BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions";   -- 1000
```

**What you'll see in Snowsight.** Go to **Catalog** » **Explorer** » **Database** » `BTL_RAW_CLD` » `coffeerus_raw` » `bean_sales_transactions`.

- **Overview** shows the table definition that Snowflake generated when it discovered the table in Glue. You never ran this statement:

  ```sql
  create or replace ICEBERG TABLE BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions"
    EXTERNAL_VOLUME = 'BTL_EXT_VOL'
    ICEBERG_VERSION = 2
    CATALOG = 'BTL_GLUE_CAT_INT'
    CATALOG_TABLE_NAME = 'bean_sales_transactions'
    CATALOG_NAMESPACE = 'coffeerus_raw'
    AUTO_REFRESH = true;
  ```

  Below it are the 17 columns from Glue, such as `coffee_bean_origin`, `net_revenue` and `customer_age_group`.
- **Preview** shows a 100-row sample, with a distribution chart above each column, read straight from the Iceberg data files in your S3 bucket. Nothing was loaded into Snowflake.

### Step 4: Writable catalog-linked database over S3 Tables

```sql
CREATE DATABASE IF NOT EXISTS BTL_GOLD_CLD
  LINKED_CATALOG = ( CATALOG = 'BTL_S3T_CAT_INT', ALLOWED_WRITE_OPERATIONS = ALL );
CREATE SCHEMA IF NOT EXISTS BTL_GOLD_CLD."coffeerus_gold";   -- creates the namespace in S3 Tables
```

### Step 5: Star schema as Iceberg

The star schema lives in two Iceberg homes. The three `DIM_*` tables are Snowflake-managed Iceberg in `s3://<s3_bucket>/iceberg/managed/`, with Snowflake Horizon as the catalog. `fact_bean_sales` and `gold_sales_by_origin_season` are in Amazon S3 Tables, namespace `coffeerus_gold`.

```mermaid
erDiagram
    DIM_COFFEE ||--o{ fact_bean_sales : "coffee_key"
    DIM_CUSTOMER ||--o{ fact_bean_sales : "age_group"
    DIM_DATE ||--o{ fact_bean_sales : "date_key = transaction_date"
    fact_bean_sales ||--o{ gold_sales_by_origin_season : "aggregated by origin, season"

    DIM_COFFEE {
        int coffee_key PK
        string bean_type
        string origin
        string roast_level
        string origin_region
    }
    DIM_CUSTOMER {
        string age_group PK
        string life_stage
    }
    DIM_DATE {
        date date_key PK
        int year
        string month_name
        string day_name
        boolean is_weekend
    }
    fact_bean_sales {
        string transaction_id
        date transaction_date FK
        int coffee_key FK
        string age_group FK
        string season
        string sales_channel
        int units_sold
        number gross_revenue
        number net_revenue
    }
    gold_sales_by_origin_season {
        string origin
        string origin_region
        string season
        int transactions
        int units_sold
        number net_revenue
    }
```

Run the two blocks of [`phase_4_star_schema.md`](.snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_4_star_schema.md):
- **Dims:** `DIM_COFFEE` (178 rows), `DIM_CUSTOMER` (6), `DIM_DATE` (31) in `BTL_LAKEHOUSE.CURATED`, as `CREATE OR REPLACE ICEBERG TABLE ... CATALOG = 'SNOWFLAKE' EXTERNAL_VOLUME = 'BTL_EXT_VOL' BASE_LOCATION = 'managed/<table>' AS SELECT ...`
- **Fact + gold:** `fact_bean_sales` (1,000) and `gold_sales_by_origin_season` (32) in `BTL_GOLD_CLD."coffeerus_gold"`, with `CREATE ICEBERG TABLE (...)` then `INSERT`. [CTAS isn't supported for the S3 Tables Iceberg REST endpoint](https://docs.snowflake.com/en/user-guide/tables-iceberg-configure-catalog-integration-rest-s3tables#limitations).

Then in Athena, workgroup `btl-lakehouse`:

```sql
SELECT origin, sum(net_revenue) AS net_revenue, sum(units_sold) AS units_sold
FROM "s3tablescatalog/<s3tables_bucket>"."coffeerus_gold"."gold_sales_by_origin_season"
WHERE season = 'Summer' GROUP BY origin ORDER BY net_revenue DESC;
```

**What you'll see in Athena.** In the **Data** panel, catalog `s3tablescatalog/<s3tables_bucket>` and database `coffeerus_gold` list the two tables Snowflake wrote, `fact_bean_sales` and `gold_sales_by_origin_season`. The query returns 8 rows, the same numbers Snowflake returned:

| # | origin | net_revenue | units_sold |
|---|---|---|---|
| 1 | Jamaica | 15392.22 | 1049 |
| 2 | Brazil | 14257.84 | 870 |
| 3 | Colombia | 10808.05 | 735 |
| 4 | Ethiopia | 8438.67 | 761 |
| 5 | Yemen | 8342.92 | 901 |
| 6 | Guatemala | 8306.64 | 686 |
| 7 | Hawaii | 7345.92 | 783 |
| 8 | Kenya | 6261.51 | 478 |

Total: **79,153.77** net revenue and **6,263** units, the golden answer.

![Athena query editor, workgroup btl-lakehouse: the Summer query on s3tablescatalog/<bucket>.coffeerus_gold.gold_sales_by_origin_season returns 8 rows, Jamaica 15392.22 / 1049 at the top](architecture/athena-check.png)

### Step 6: Consistency check (required)

Create `FACT_BEAN_SALES_V`, `BTL_SALES_SV` and `BTL_LAKEHOUSE_AGENT` from [`phase_5_semantic_agent.md`](.snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_5_semantic_agent.md). Ask the agent **"What were Summer net revenue and units sold by bean origin?"** and compare with:

```sql
SELECT "coffee_bean_origin" AS origin, ROUND(SUM("net_revenue"), 2) AS net_revenue, SUM("units_sold") AS units_sold
FROM BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions"
WHERE "season" = 'Summer'
GROUP BY origin ORDER BY net_revenue DESC;
```

**Pass** only if all 8 origins match exactly. Summer total 79,153.77 / 6,263.

**What you'll see in Snowsight.** Go to **AI** » **Agent Studio** » **CoffeeRUs Lakehouse Analyst** (`BTL_LAKEHOUSE_AGENT`) and ask the golden question on the **Preview** tab, or select **Preview in Snowflake CoWork** to chat with the agent there. It answers through the semantic view (*Ran 1 query · 1 verified query*: the golden verified query) with a table of all 8 origins and the totals, **$79,153.77** and **6,263** units, the same as the SQL above.

![The CoffeeRUs Lakehouse Analyst in Snowflake CoWork answering the golden question: 1 verified query, a table of 8 origins with Jamaica 15,392.22 / 1049 at the top, total Summer net revenue $79,153.77 and 6,263 units](architecture/agent-cowork-check.png)

### Step 7: Ask from AWS over MCP

Create the MCP server and `BTL_MCP_ROLE` from [`phase_6_mcp.md`](.snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_6_mcp.md). The server exposes one tool, the agent, so AWS clients answer through the semantic view and can't run raw SQL:

```sql
CREATE OR REPLACE MCP SERVER BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_MCP
  FROM SPECIFICATION $$
  tools:
    - title: "CoffeeRUs Lakehouse Analyst"
      name: "coffeerus_lakehouse_analyst"
      type: "CORTEX_AGENT_RUN"
      identifier: "BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_AGENT"
      description: "Answers CoffeeRUs bean sales questions: net and gross revenue, units and transactions by bean origin, region, bean type, roast, season, channel, age group and date. Data is Apache Iceberg on AWS (S3 Tables + S3)."
  $$;
```

Then follow one branch of the phase file:
- **AWS Quick:** OAuth integration `BTL_QUICK_OAUTH` and an MCP action connector in Quick. The client ID and secret go into the `btl-lakehouse/quick-oauth` secret.

  In CloudShell, from the `mcp/` folder, `bash put_secret.sh quick` asks for the client ID and the client secret without `+`. It doesn't echo the secret, and stores both in `btl-lakehouse/quick-oauth`:

  ![CloudShell: bash put_secret.sh quick prompts for the BTL_QUICK_OAUTH client ID and secret, then prints Stored in Secrets Manager: btl-lakehouse/quick-oauth](architecture/cloudshell-put-secret.png)

- **AgentCore:** service user `BTL_AGENTCORE_SVC` with a 30-day programmatic access token (the length of a Snowflake trial), stored in `btl-lakehouse/agentcore-pat`. In CloudShell, `mcp/agentcore/create_gateway.sh` builds the gateway and `ask_gateway.py` asks the question.

  From the `mcp/` folder, with the gateway role ARN in `$ROLE_ARN` (stack output `AgentCoreGatewayRoleArn`), `bash agentcore/create_gateway.sh '<mcp_server_url>' "$ROLE_ARN"` prints the gateway URL and a `READY` target. Then `python3 agentcore/ask_gateway.py '<gateway_url>'` lists the tools and asks the golden question.

**What you'll see.** Whichever branch you run, the agent answers through the MCP server with the same 8 origins, **$79,153.77** and **6,263** units. Left, AWS Quick calls the `coffeerus_lakehouse_analyst` tool and shows the table; right, `ask_gateway.py` gets the same answer through the AgentCore gateway:

![Side by side: AWS Quick answers the golden question with a table of 8 origins (Jamaica $15,392.22 / 1,049 at the top) and $79,153.77 from 6,263 units; CloudShell shows create_gateway.sh reaching a READY target and ask_gateway.py returning the same answer through the AgentCore gateway](architecture/phase6-quick-agentcore.png)

### Cleanup

See [`phase_8_cleanup.md`](.snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_8_cleanup.md). In short: drop the MCP server, the Phase 6 integration or service user, and `BTL_MCP_ROLE`; drop the agent and semantic view; set `PURGE_ON_DROP_TABLE = TRUE` on `BTL_GOLD_CLD` and drop its tables, schema and database; drop `BTL_LAKEHOUSE` and `BTL_RAW_CLD`; drop both catalog integrations, the external volume and the warehouse. Then delete the Quick connector or the AgentCore gateway, and the `btl-prework` stack. The stack empties its buckets first; its two secrets are deleted immediately, with no recovery window.

---

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---|---|---|
| `RawRowCounts` = `error` | The stack couldn't read the CSVs from `DataBaseUrl`, or an Athena statement failed | Read the `SeedData` failure reason in the stack's **Events** tab (it names the file or statement), then the seed function's CloudWatch log; or use **Manual data load** in Step 0 |
| Stack fails on `S3TablesCatalog` | S3 Tables integration already on in this Region | Redeploy with **Turn on S3 Tables integration** = `already enabled` |
| `SYSTEM$VERIFY_*` fails with `sts:AssumeRole` | Trust policy missing an external ID or IAM user ARN | Re-run the `DESC` commands and update the trust policy |
| Trust worked, then broke | An integration or volume was re-created (new external ID) | Update the trust policy with the new external ID |
| `SHOW ICEBERG TABLES` empty | Glue permissions, namespace typo, or Lake Formation mode | `SELECT SYSTEM$CATALOG_LINK_STATUS('BTL_RAW_CLD');` |
| `invalid identifier` on catalog-linked columns | Unquoted or uppercase Glue / S3 Tables names | Quote them: `"coffeerus_raw"."bean_sales_transactions"`, `"net_revenue"` |
| CTAS fails in `BTL_GOLD_CLD` | [Not supported for S3 Tables](https://docs.snowflake.com/en/user-guide/tables-iceberg-configure-catalog-integration-rest-s3tables#limitations) | `CREATE ICEBERG TABLE` with columns, then `INSERT` |
| Athena can't see `s3tablescatalog` | Analytics services integration off | **S3** → **Table buckets** → **Enable integration** |
| Agent answer ≠ SQL | Season derived from dates, or a join fan-out | See the FAIL table in `phase_5_semantic_agent.md` |
| Quick: `invalid_client`, or queries under the wrong role | A `+` in the client secret, or the user's default role isn't `BTL_MCP_ROLE` | Phase 6: use the `+`-free secret; set the default role for the lab, then restore it |
| Workspace from Git: `Location '…' is not allowed by integration BTL_GIT_API` | The integration's allowed prefix doesn't match the repository URL, often because `BTL_GIT_API` already existed from an earlier run | `ALTER API INTEGRATION BTL_GIT_API SET API_ALLOWED_PREFIXES = ('https://github.com/sfc-gh-mlaw/btl_snowflake_aws_lakehouse');` then create the workspace again |
| Quick or AgentCore blocked (390422) | The account has a network policy | Phase 6 **Network policy** step, with your administrator's OK |

---

## Resources

- [Snowflake and AWS: Building the Agentic Enterprise (re:Invent 2026)](https://www.snowflake.com/en/blog/snowflake-aws-reinvent-2026-agentic-enterprise/)
- [New categories and benefits for AWS Data Competency Partners](https://aws.amazon.com/blogs/apn/new-categories-and-benefits-for-aws-data-competency-partners/)
- [Configure a catalog integration for AWS Glue Iceberg REST](https://docs.snowflake.com/en/user-guide/tables-iceberg-configure-catalog-integration-rest-glue)
- [Configure a catalog integration for Amazon S3 Tables](https://docs.snowflake.com/en/user-guide/tables-iceberg-configure-catalog-integration-rest-s3tables)
- [CREATE DATABASE (catalog-linked)](https://docs.snowflake.com/en/sql-reference/sql/create-database-catalog-linked)
- [CREATE EXTERNAL VOLUME](https://docs.snowflake.com/en/sql-reference/sql/create-external-volume)
- [CREATE SEMANTIC VIEW](https://docs.snowflake.com/en/sql-reference/sql/create-semantic-view)
- [Create and manage Cortex Agents](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-agents-manage)
- [Snowflake-managed MCP server](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-agents-mcp)
- [Cortex Code documentation](https://docs.snowflake.com/en/user-guide/cortex-code/cortex-code)

CoffeeRUs is a demo brand, and its data is synthetic. If you have questions, reach out to your Snowflake account team.
