# Phase 2: Read AWS Glue Iceberg in place (11-16 min)

> **RULES**: Present every `📖` block in full. STOP at every marker. Glue names are lowercase: always double-quote schema, table and column names from this database.

---

### 📖 What is a catalog-linked database?

A **catalog-linked database (CLD)** is a normal Snowflake database whose schemas and tables come from an **external Iceberg REST catalog**, here AWS Glue. Snowflake discovers the Glue databases and tables, registers them in Horizon Catalog, and re-checks for changes every 30 seconds by default.

- **Zero-copy**: Snowflake reads the Parquet files Athena wrote, straight from `s3://<s3_bucket>/iceberg/raw/`. When Athena commits a new snapshot, the next Snowflake query sees it.
- **Read-only, by choice**: `ALLOWED_WRITE_OPERATIONS = NONE`, because the raw layer belongs to the AWS team. A Glue catalog-linked database **can be writable too**: with `ALLOWED_WRITE_OPERATIONS = ALL` and Glue write permissions on the IAM role, Snowflake creates and writes Iceberg tables that Glue and Athena see straight away. A writable link also propagates drops back to the catalog, which is why the lab keeps the AWS team's raw tables read-only. You'll use a writable link on S3 Tables in Phase 3, and `extras/` shows the same on Glue.
- **Quoted lowercase names**: `BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions"`, `"net_revenue"`.

> 🛑 **STOP** — Wait for **"go"** before executing.

---

**[EXECUTE AFTER "go"]**

```sql
USE ROLE ACCOUNTADMIN;

CREATE WAREHOUSE IF NOT EXISTS BTL_WH
  WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE;

CREATE DATABASE IF NOT EXISTS BTL_RAW_CLD
  LINKED_CATALOG = (
    CATALOG = 'BTL_GLUE_CAT_INT',
    ALLOWED_NAMESPACES = ('coffeerus_raw'),
    ALLOWED_WRITE_OPERATIONS = NONE )
  EXTERNAL_VOLUME = 'BTL_EXT_VOL'
  COMMENT = 'Better Together Lakehouse: zero-copy read of AWS Glue coffeerus_raw';

SHOW ICEBERG TABLES IN DATABASE BTL_RAW_CLD;
```

**Expected**: 5 tables in schema `coffeerus_raw`: `bean_sales_transactions`, `calendar`, `coffee_catalog`, `customer_demographics`, `customer_engagement`. The first sync usually takes under a minute. If there are no tables after 2 minutes, run the diagnostic:

```sql
SELECT f.value:errorCode::STRING AS error_code, f.value:errorMessage::STRING AS error_message
FROM (SELECT PARSE_JSON(SYSTEM$CATALOG_LINK_STATUS('BTL_RAW_CLD')) AS s),
     LATERAL FLATTEN(INPUT => s, PATH => 'failureDetails', OUTER => TRUE) f;
```

| `error_message` mentions | Likely cause |
|---|---|
| `s3:GetObject` AccessDenied | External volume trust or bucket name wrong. Re-run the Phase 1 verify |
| `glue:GetTable` | IAM policy doesn't cover `coffeerus_raw` (stack modified?) |
| Lake Formation | Account uses Lake Formation permissions. See README troubleshooting |

Then the zero-copy proof:

```sql
USE WAREHOUSE BTL_WH;

SELECT 'bean_sales_transactions' AS table_name, COUNT(*) AS row_count FROM BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions" UNION ALL
SELECT 'coffee_catalog',        COUNT(*) FROM BTL_RAW_CLD."coffeerus_raw"."coffee_catalog"        UNION ALL
SELECT 'customer_demographics', COUNT(*) FROM BTL_RAW_CLD."coffeerus_raw"."customer_demographics" UNION ALL
SELECT 'calendar',              COUNT(*) FROM BTL_RAW_CLD."coffeerus_raw"."calendar"              UNION ALL
SELECT 'customer_engagement',   COUNT(*) FROM BTL_RAW_CLD."coffeerus_raw"."customer_engagement";

SELECT "coffee_bean_origin" AS origin, COUNT(*) AS transactions,
       SUM("units_sold") AS units, SUM("net_revenue") AS net_revenue
FROM BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions"
GROUP BY origin ORDER BY net_revenue DESC;
```

**Expected**: 1,000 rows in each table, and 8 origins (Brazil, Colombia, Ethiopia, Guatemala, Hawaii, Jamaica, Kenya, Yemen).

**30-second look in Snowsight**: **Catalog** » **Explorer** » **Database** » `BTL_RAW_CLD` » `coffeerus_raw` » `bean_sales_transactions`. The **Overview** tab shows the `CREATE ICEBERG TABLE` definition that Snowflake generated when it discovered the table in Glue, which you never ran: `CATALOG = 'BTL_GLUE_CAT_INT'`, `EXTERNAL_VOLUME = 'BTL_EXT_VOL'`, `CATALOG_NAMESPACE = 'coffeerus_raw'` and `AUTO_REFRESH = true`, with the 17 columns from Glue below it. **Preview** shows a 100-row sample, with a distribution chart above each column, read straight from the Iceberg data files in your S3 bucket. Nothing was loaded into Snowflake.

---

### 📖 What just happened

- Nothing was loaded. Snowflake is querying the Iceberg tables Athena wrote, through the Glue catalog.
- Queries **through Snowflake** get Horizon governance: masking and row access policies and tags work on CLD tables. Athena reads the same files under IAM / Lake Formation. Same data, two engines, two policy planes, so keep them aligned.

> 💡 **Checkpoint** — 5 tables × 1,000 rows? Say **"go"** for Phase 3.

---

### Catch-up (only if asked)

Run the warehouse, `CREATE DATABASE BTL_RAW_CLD` and the row-count query in one turn.

---

**Phase 2 complete.** **When the participant says "go", READ `phases/phase_3_write_s3tables.md` and follow it exactly.**
