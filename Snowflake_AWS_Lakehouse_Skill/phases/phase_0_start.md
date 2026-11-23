# Phase 0: Start (0-3 min)

> **RULES**: Present the `📖` block in full, then collect the values. Do not run any SQL in this phase.

---

### 📖 The problem, and what we will build

Most AWS customers keep the same data in several places: Parquet in S3 for Athena, an extract for SageMaker, and a copy loaded into the warehouse. Every copy needs a pipeline, a set of permissions and someone to keep it in sync, and different teams end up quoting different numbers.

In this lab, the data lives **once**, in your S3 account, as **Apache Iceberg**:

1. **Connect** Snowflake to AWS Glue and Amazon S3 Tables (catalog integrations) and to your bucket (external volume), with one IAM trust policy.
2. **Read** the Glue tables in place through a **catalog-linked database**. No load, no copy.
3. **Connect S3 Tables for writing** with a writable catalog-linked database.
4. **Write back** a star schema as Iceberg: dimensions as Snowflake-managed Iceberg in your bucket, fact and gold tables into Amazon S3 Tables. Athena reads them straight away.
5. **Answer** the golden question with a semantic view and a Cortex Agent, and prove it matches plain SQL.
6. **Act** from AWS: Amazon Quick or AgentCore asks the same question through a Snowflake-managed MCP server.

**The golden question**: *"What were Summer net revenue and units sold by bean origin?"*

Open `architecture/reference-architecture.html` in a browser to follow along. Each step in the diagram matches a phase.

> 🛑 **STOP** — Ask the participant to paste the value of the stack output **`CoCoLabValues`** (one line), and to confirm the output **`RawRowCounts`** shows `1000` for all 5 tables. Wait for both.

---

### Values to collect

The `CoCoLabValues` line has this shape:

```
aws_account_id=<12 digits> aws_region=<region> s3_bucket=<bucket> s3tables_bucket=<table bucket> iam_role_name=<role name>
```

CoCo parses it into the five placeholders used in every later phase:

| Placeholder | Example shape |
|---|---|
| `<aws_account_id>` | `123456789012` |
| `<aws_region>` | `us-west-2` |
| `<s3_bucket>` | `btl-lakehouse-123456789012-us-west-2` |
| `<s3tables_bucket>` | `btl-coffeerus-gold` |
| `<iam_role_name>` | `btl-snowflake-lakehouse-role-us-west-2` |

CoCo repeats the five values back as a table and asks the participant to confirm them.

| If… | Then |
|---|---|
| `RawRowCounts` says `not seeded` | The stack was deployed without `DataBaseUrl`. Follow **Manual data load** in the README (upload the 5 CSVs, run `aws/athena_load_raw_iceberg.sql` in Athena workgroup `btl-lakehouse`), then continue |
| `RawRowCounts` says `error` | Open the stack's **Events** tab, read the `SeedData` failure reason, and see README troubleshooting |
| The Snowflake account is in a different Region | The lab still works; cross-Region reads add latency and data transfer cost |

> 💡 **Checkpoint** — Are the five values confirmed? Say **"go"** to start Phase 1.

---

**Phase 0 complete.** **When the participant says "go", READ `phases/phase_1_connect.md` and follow it exactly.**
