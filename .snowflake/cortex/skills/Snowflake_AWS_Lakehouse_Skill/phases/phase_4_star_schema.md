# Phase 4: Star schema as Iceberg, in two homes (18-27 min)

> **RULES**: Present every `📖` block in full. STOP at every marker. S3 Tables and Glue names are lowercase and quoted.

---

### 📖 The model

```
                 DIM_COFFEE  (Snowflake-managed Iceberg, your S3 bucket)
                      | coffee_key
DIM_DATE -- date_key -+- fact_bean_sales -- age_group -- DIM_CUSTOMER
 (managed)            |   (Amazon S3 Tables)              (managed)
                      v
              gold_sales_by_origin_season (Amazon S3 Tables)
```

| Table | Home | Rows |
|---|---|---|
| `DIM_COFFEE` | Snowflake-managed Iceberg | 178 |
| `DIM_CUSTOMER` | Snowflake-managed Iceberg | 6 |
| `DIM_DATE` | Snowflake-managed Iceberg | 31 |
| `fact_bean_sales` | Amazon S3 Tables | 1,000 |
| `gold_sales_by_origin_season` | Amazon S3 Tables | 32 |

**About the data**: CoffeeRUs is synthetic. `season` is a campaign attribute on each sale, not something worked out from the date. The bean and customer IDs in the sales file don't match the other raw files, so the dimensions are built from the attributes on the sales rows, which keeps every join exact.

**Step A, dims**: `CATALOG = 'SNOWFLAKE'` makes Horizon the Iceberg catalog. `EXTERNAL_VOLUME` + `BASE_LOCATION` put the Parquet and metadata files in `s3://<s3_bucket>/iceberg/managed/`. CTAS works because Snowflake is the catalog.

> 🛑 **STOP** — Wait for **"go"** before executing.

---

**[EXECUTE AFTER "go"]**

```sql
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE BTL_WH;
CREATE DATABASE IF NOT EXISTS BTL_LAKEHOUSE
  COMMENT = 'Better Together Lakehouse: managed Iceberg dims, semantic view, agent, MCP server';
CREATE SCHEMA IF NOT EXISTS BTL_LAKEHOUSE.CURATED;
USE SCHEMA BTL_LAKEHOUSE.CURATED;

-- The dims are rebuilt from the raw data on every run (same keys each time), so this block
-- is safe to re-run. COPY GRANTS keeps the Phase 6 grants.

CREATE OR REPLACE ICEBERG TABLE DIM_COFFEE
  CATALOG = 'SNOWFLAKE' EXTERNAL_VOLUME = 'BTL_EXT_VOL' BASE_LOCATION = 'managed/dim_coffee'
  COPY GRANTS
AS
SELECT ROW_NUMBER() OVER (ORDER BY origin, bean_type, roast_level) AS coffee_key,
       bean_type, origin, roast_level,
       CASE origin
         WHEN 'Brazil' THEN 'South America' WHEN 'Colombia' THEN 'South America'
         WHEN 'Guatemala' THEN 'Central America' WHEN 'Jamaica' THEN 'Caribbean'
         WHEN 'Hawaii' THEN 'Pacific' WHEN 'Ethiopia' THEN 'Africa'
         WHEN 'Kenya' THEN 'Africa' WHEN 'Yemen' THEN 'Middle East' ELSE 'Other'
       END AS origin_region
FROM (SELECT DISTINCT "coffee_bean_type" AS bean_type, "coffee_bean_origin" AS origin,
                      "coffee_bean_roast_level" AS roast_level
      FROM BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions");

CREATE OR REPLACE ICEBERG TABLE DIM_CUSTOMER
  CATALOG = 'SNOWFLAKE' EXTERNAL_VOLUME = 'BTL_EXT_VOL' BASE_LOCATION = 'managed/dim_customer'
  COPY GRANTS
AS
SELECT age_group,
       CASE WHEN age_group IN ('18-25', '26-35') THEN 'Young adult'
            WHEN age_group IN ('36-45', '46-55') THEN 'Mid-career'
            ELSE 'Mature' END AS life_stage
FROM (SELECT DISTINCT "customer_age_group" AS age_group
      FROM BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions");

CREATE OR REPLACE ICEBERG TABLE DIM_DATE
  CATALOG = 'SNOWFLAKE' EXTERNAL_VOLUME = 'BTL_EXT_VOL' BASE_LOCATION = 'managed/dim_date'
  COPY GRANTS
AS
SELECT d AS date_key, YEAR(d) AS year, MONTHNAME(d) AS month_name, DAYNAME(d) AS day_name,
       DAYOFWEEKISO(d) IN (6, 7) AS is_weekend
FROM (SELECT DATEADD('day', SEQ4(), '2026-01-01'::DATE) AS d FROM TABLE(GENERATOR(ROWCOUNT => 31)));

SELECT 'DIM_COFFEE' AS table_name, COUNT(*) AS row_count FROM DIM_COFFEE UNION ALL
SELECT 'DIM_CUSTOMER', COUNT(*) FROM DIM_CUSTOMER UNION ALL
SELECT 'DIM_DATE', COUNT(*) FROM DIM_DATE;
```

**Expected**: 178 / 6 / 31.

---

### 📖 Step B: writing into Amazon S3 Tables

Now Snowflake writes into a catalog **AWS** owns, through `BTL_GOLD_CLD`:
- **No CTAS** on the S3 Tables Iceberg REST endpoint ([Snowflake docs: S3 Tables limitations](https://docs.snowflake.com/en/user-guide/tables-iceberg-configure-catalog-integration-rest-s3tables#limitations)). Create the table with columns, then `INSERT ... SELECT`. Each `INSERT` commits a new Iceberg snapshot to S3 Tables.
- **Lowercase, quoted names**, matching what S3 Tables stores. That also keeps the tables visible to Athena.

> 🛑 **STOP** — Wait for **"go"** before executing.

---

**[EXECUTE AFTER "go"]**

```sql
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE BTL_WH;

CREATE ICEBERG TABLE IF NOT EXISTS BTL_GOLD_CLD."coffeerus_gold"."fact_bean_sales" (
  "transaction_id" STRING, "transaction_date" DATE, "coffee_key" INT, "age_group" STRING,
  "season" STRING, "sales_channel" STRING, "units_sold" INT,
  "gross_revenue" NUMBER(12,2), "net_revenue" NUMBER(12,2));

INSERT INTO BTL_GOLD_CLD."coffeerus_gold"."fact_bean_sales"
SELECT s."transaction_id", s."transaction_ts"::DATE, c.coffee_key, s."customer_age_group",
       s."season", s."sales_channel", s."units_sold", s."gross_revenue", s."net_revenue"
FROM BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions" s
JOIN BTL_LAKEHOUSE.CURATED.DIM_COFFEE c
  ON c.bean_type = s."coffee_bean_type" AND c.origin = s."coffee_bean_origin"
 AND c.roast_level = s."coffee_bean_roast_level"
-- Safe to re-run: loads only into an empty table
WHERE NOT EXISTS (SELECT 1 FROM BTL_GOLD_CLD."coffeerus_gold"."fact_bean_sales");

CREATE ICEBERG TABLE IF NOT EXISTS BTL_GOLD_CLD."coffeerus_gold"."gold_sales_by_origin_season" (
  "origin" STRING, "origin_region" STRING, "season" STRING, "transactions" INT,
  "units_sold" INT, "net_revenue" NUMBER(14,2));

INSERT INTO BTL_GOLD_CLD."coffeerus_gold"."gold_sales_by_origin_season"
SELECT c.origin, c.origin_region, f."season", COUNT(*), SUM(f."units_sold"), SUM(f."net_revenue")
FROM BTL_GOLD_CLD."coffeerus_gold"."fact_bean_sales" f
JOIN BTL_LAKEHOUSE.CURATED.DIM_COFFEE c ON c.coffee_key = f."coffee_key"
WHERE NOT EXISTS (SELECT 1 FROM BTL_GOLD_CLD."coffeerus_gold"."gold_sales_by_origin_season")
GROUP BY c.origin, c.origin_region, f."season";

SELECT 'fact_bean_sales' AS table_name, COUNT(*) AS row_count FROM BTL_GOLD_CLD."coffeerus_gold"."fact_bean_sales"
UNION ALL
SELECT 'gold_sales_by_origin_season', COUNT(*) FROM BTL_GOLD_CLD."coffeerus_gold"."gold_sales_by_origin_season";

-- The golden question, across three Iceberg homes (S3 Tables fact + Snowflake-managed dims)
SELECT c.origin, SUM(f."net_revenue") AS net_revenue, SUM(f."units_sold") AS units_sold
FROM BTL_GOLD_CLD."coffeerus_gold"."fact_bean_sales" f
JOIN BTL_LAKEHOUSE.CURATED.DIM_COFFEE c ON c.coffee_key = f."coffee_key"
WHERE f."season" = 'Summer'
GROUP BY c.origin ORDER BY net_revenue DESC;
```

**Expected**:
- **Row counts**: fact 1,000 and gold 32. If the fact count is below 1,000, the DIM_COFFEE join dropped rows, so re-check Step A.
- **Golden question**: 8 origins. The top three are **Jamaica 15,392.22 / 1,049**, **Brazil 14,257.84 / 870** and **Colombia 10,808.05 / 735**, and the Summer total is **79,153.77 / 6,263**.

| If `CREATE ICEBERG TABLE` in `BTL_GOLD_CLD` fails with… | Then |
|---|---|
| `CTAS not supported` | You used `AS SELECT`. Use the column list, then `INSERT` |
| `s3tables:CreateTable` / `PutTableData` | Phase 1 `s3tables_check`. Re-run it |
| The table already exists from an earlier attempt | `IF NOT EXISTS` skips it. Check the counts before inserting again |

---

## ⏸ STOP — Athena reads what Snowflake wrote (~1 min)

1. AWS console → **Athena** → workgroup **`btl-lakehouse`** → **Query editor**.
2. Data source **AwsDataCatalog**, catalog **`s3tablescatalog/<s3tables_bucket>`**, database **`coffeerus_gold`**.
3. Run:

```sql
SELECT origin, sum(net_revenue) AS net_revenue, sum(units_sold) AS units_sold
FROM "s3tablescatalog/<s3tables_bucket>"."coffeerus_gold"."gold_sales_by_origin_season"
WHERE season = 'Summer' GROUP BY origin ORDER BY net_revenue DESC;
```

**Expected**: the same 8 rows Snowflake returned. The **Data** panel lists `fact_bean_sales` and `gold_sales_by_origin_season` under `coffeerus_gold`.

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

Total 79,153.77 / 6,263.

> ⚠️ If `s3tablescatalog` isn't listed, the stack was deployed with **Turn on S3 Tables integration** = `already enabled`, but the account never actually turned it on. Open **S3** → **Table buckets** → **Enable integration**, then refresh Athena. If you're short on time, skip this check: it doesn't affect Snowflake.

> 💡 **Checkpoint** — Same numbers in Athena? Say **"go"** for Phase 5.

---

### Catch-up (only if asked)

Run Step A and Step B SQL in one turn, then present the Athena step.

---

**Phase 4 complete.** **When the participant says "go", READ `phases/phase_5_semantic_agent.md` and follow it exactly.**
