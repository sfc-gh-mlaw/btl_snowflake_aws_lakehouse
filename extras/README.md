# Extras: optional follow-ons after the 45-minute lab

None of these are part of the timed lab. Each one builds on the objects it leaves behind. Run them before cleanup.

| Topic | What to try | Notes |
|---|---|---|
| Snowsight point-and-click setup for S3 Tables | **Catalog** » **Connections** in Snowsight: the UI flow creates its own S3 Tables catalog integration and writable catalog-linked database, and guides you through its IAM role and trust setup | In the dry run it didn't offer to reuse `BTL_S3T_CAT_INT`, so it's an alternative to the SQL in Phases 1 and 3, not a replacement for part of them. It needs its own IAM trust entry |
| Live two-way round trip | In Athena, `INSERT` a row into `coffeerus_raw.calendar`, then re-run the Snowflake count on `BTL_RAW_CLD`. It shows 1,001 once the catalog-linked database syncs (30 s by default) | Shows that a new Iceberg snapshot is visible to the other engine with no reload |
| Bidirectional Glue | Snowflake writes an Iceberg table into Glue, and Athena reads it. See [Bidirectional Glue](#bidirectional-glue) below | The lab links Glue read-only by choice. A Glue catalog-linked database can be writable too |
| Governance boundary | Add a masking policy on a `BTL_RAW_CLD` column, then compare the result in Snowflake and in Athena | Horizon policies apply to queries through Snowflake. Athena reads the same files under IAM / Lake Formation |
| More golden questions | Add verified queries to `BTL_SALES_SV` (for example, net revenue by channel and season) and ask them from Quick or AgentCore | Keep every verified query checked against SQL over `BTL_RAW_CLD` |
| Production identity for AgentCore | Replace the lab's authentication policy (`ENFORCED_NOT_REQUIRED`) with a network policy for the AgentCore egress IPs, or with OAuth client credentials | The lab relaxes the network-policy requirement for one service user only |

For the full CoffeeRUs open lakehouse, see the internal `openlakehouse-aws-snowflake` repo. It covers SageMaker over Horizon IRC, Iceberg v3 and the longer 95-minute lab.

---

## Bidirectional Glue

In the lab, `BTL_RAW_CLD` links Glue **read-only** (`ALLOWED_WRITE_OPERATIONS = NONE`) because the raw layer belongs to the AWS team, and Snowflake does its writes into S3 Tables. That's a design choice, not a limit: a catalog-linked database over Glue can be **writable**, so Snowflake creates Iceberg tables in Glue and writes to them with `INSERT`, `UPDATE`, `DELETE` and `MERGE`, and Athena reads them straight away.

This extra writes into a **separate sandbox Glue database**, `coffeerus_sandbox`, so `coffeerus_raw` stays read-only.

> These steps follow the Snowflake documentation linked below. They haven't been run in a lab dry run yet.

**1. AWS: create the sandbox database and allow writes to it.**

In Athena, workgroup `btl-lakehouse`:

```sql
CREATE DATABASE coffeerus_sandbox;
```

In IAM, add this inline policy to the stack's Snowflake role `btl-snowflake-lakehouse-role-<region>`. It allows Glue writes on the sandbox database only. The role's existing S3 permissions already cover writes under `s3://<s3_bucket>/iceberg/`.

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "GlueSandboxReadWrite",
    "Effect": "Allow",
    "Action": ["glue:GetDatabase", "glue:GetTable", "glue:GetTables",
               "glue:CreateTable", "glue:UpdateTable", "glue:DeleteTable"],
    "Resource": [
      "arn:aws:glue:<aws_region>:<aws_account_id>:catalog",
      "arn:aws:glue:<aws_region>:<aws_account_id>:database/coffeerus_sandbox",
      "arn:aws:glue:<aws_region>:<aws_account_id>:table/coffeerus_sandbox/*"
    ]
  }]
}
```

**2. Snowflake: a writable link to the sandbox database.** It reuses `BTL_GLUE_CAT_INT` and `BTL_EXT_VOL`, so there's no new trust policy.

```sql
USE ROLE ACCOUNTADMIN;
CREATE DATABASE IF NOT EXISTS BTL_SANDBOX_CLD
  LINKED_CATALOG = (
    CATALOG = 'BTL_GLUE_CAT_INT',
    ALLOWED_NAMESPACES = ('coffeerus_sandbox'),
    ALLOWED_WRITE_OPERATIONS = ALL )
  EXTERNAL_VOLUME = 'BTL_EXT_VOL';
```

**3. Snowflake writes an Iceberg table into Glue.** Glue names are lowercase and quoted. CTAS isn't supported for Glue, so create the table, then `INSERT`:

```sql
USE WAREHOUSE BTL_WH;
CREATE ICEBERG TABLE BTL_SANDBOX_CLD."coffeerus_sandbox"."summer_by_origin" (
  "origin" STRING, "net_revenue" NUMBER(14,2), "units_sold" INT);

INSERT INTO BTL_SANDBOX_CLD."coffeerus_sandbox"."summer_by_origin"
SELECT "origin", SUM("net_revenue"), SUM("units_sold")
FROM BTL_GOLD_CLD."coffeerus_gold"."gold_sales_by_origin_season"
WHERE "season" = 'Summer'
GROUP BY "origin";
```

**4. Athena reads what Snowflake wrote.** Expect 8 origins, Summer total 79,153.77 / 6,263:

```sql
SELECT * FROM coffeerus_sandbox.summer_by_origin ORDER BY net_revenue DESC;
```

**Cleanup** (before Phase 8 and the stack delete, because the sandbox database isn't part of the stack):

```sql
-- Athena
DROP TABLE coffeerus_sandbox.summer_by_origin;
DROP DATABASE coffeerus_sandbox;
```

```sql
-- Snowflake
DROP DATABASE IF EXISTS BTL_SANDBOX_CLD;
```

Then remove the inline policy from the IAM role. Dropping a Glue table from Snowflake doesn't delete its files, because Glue doesn't honor `PURGE`; the stack delete empties the bucket.

References: [Write support for externally managed Iceberg tables](https://docs.snowflake.com/en/user-guide/tables-iceberg-externally-managed-writes) · [Catalog integration for AWS Glue Iceberg REST (read and write IAM policy)](https://docs.snowflake.com/en/user-guide/tables-iceberg-configure-catalog-integration-rest-glue) · [ALTER DATABASE (catalog-linked)](https://docs.snowflake.com/en/sql-reference/sql/alter-database-catalog-linked)
