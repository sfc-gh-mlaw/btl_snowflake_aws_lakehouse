# Phase 3: Connect Amazon S3 Tables for writing (16-18 min)

> **RULES**: Present every `📖` block in full. STOP at every marker. This phase is SQL only. The Snowsight wizard isn't part of the hands-on path: it creates its own S3 Tables catalog integration and needs a separate IAM setup. The facilitator may show it on screen (see the facilitator note at the end).

---

### 📖 Two ways Snowflake writes Iceberg on AWS

| | Snowflake-managed Iceberg (dims, Phase 4) | Iceberg in Amazon S3 Tables (fact + gold, Phase 4) |
|---|---|---|
| Catalog of record | **Snowflake Horizon Catalog** (`CATALOG = 'SNOWFLAKE'`) | **Amazon S3 Tables** (AWS owns the catalog) |
| Where the files land | `s3://<s3_bucket>/iceberg/managed/` through `BTL_EXT_VOL` | Your table bucket, through vended credentials |
| Table maintenance | Snowflake | AWS (compaction, snapshot expiry) |
| How Snowflake writes | `CREATE ICEBERG TABLE ... AS SELECT` | Through a **writable catalog-linked database**: `CREATE SCHEMA` creates the namespace, `CREATE ICEBERG TABLE (...)` + `INSERT` creates and fills the table |

**Rule of thumb**: if Snowflake is the main producer, use Snowflake-managed Iceberg. If the AWS team owns the table lifecycle and wants AWS-native maintenance, write into S3 Tables.

Now you'll create a **writable** catalog-linked database over your S3 table bucket. It reuses `BTL_S3T_CAT_INT` from Phase 1, so the trust you already set up still applies, and no new IAM step is needed.

> 🛑 **STOP** — Wait for **"go"** before executing.

---

### 📖 A writable catalog-linked database

`ALLOWED_WRITE_OPERATIONS = ALL` is the only difference from Phase 2's read-only link. In this database, `CREATE SCHEMA` doesn't just create a Snowflake object: Snowflake calls the S3 Tables Iceberg REST API and creates the **namespace in your table bucket**. S3 Tables names are lowercase, so quote them.

**[EXECUTE AFTER "go"]**

```sql
USE ROLE ACCOUNTADMIN;
CREATE DATABASE IF NOT EXISTS BTL_GOLD_CLD
  LINKED_CATALOG = ( CATALOG = 'BTL_S3T_CAT_INT', ALLOWED_WRITE_OPERATIONS = ALL )
  COMMENT = 'Better Together Lakehouse: writable link to the S3 Tables gold bucket';
```

**[EXECUTE AFTER "go"]** (same turn)

```sql
USE ROLE ACCOUNTADMIN;

SELECT SYSTEM$GET_CATALOG_LINKED_DATABASE_CONFIG('BTL_GOLD_CLD') AS gold_cld_config;

CREATE SCHEMA IF NOT EXISTS BTL_GOLD_CLD."coffeerus_gold";

SHOW SCHEMAS IN DATABASE BTL_GOLD_CLD;
SELECT SYSTEM$CATALOG_LINK_STATUS('BTL_GOLD_CLD') AS link_status;
```

**Expected**:
- The config shows catalog `BTL_S3T_CAT_INT` and write operations `ALL`.
- Schema `coffeerus_gold` is listed.
- The link status has no `failureDetails`.

| If… | Then |
|---|---|
| The config shows write operations `NONE` | The database was created read-only. `DROP DATABASE BTL_GOLD_CLD;` and run the first block again |
| `CREATE SCHEMA` fails with `s3tables:CreateNamespace` | Phase 1 `s3tables_check` didn't pass. Re-run it |

**Optional AWS check**: **S3** → **Table buckets** → `<s3tables_bucket>` shows namespace `coffeerus_gold`, created by Snowflake.

> 💡 **Checkpoint** — `coffeerus_gold` exists? Say **"go"** for Phase 4.

---

### Catch-up (only if asked)

Run both blocks in one turn.

---

<!-- Facilitator note (not shown to participants): Snowsight also has a point-and-click flow for S3 Tables
(Catalog » Connections). In the Nov 2026 dry run it did NOT offer to reuse an existing catalog integration:
it creates its own S3 Tables integration and walks through its own IAM role/trust setup, so it doesn't fit
the 45-minute path. Show it on screen as "the UI way to do Phases 1 + 3 for S3 Tables" if time allows,
without creating anything. extras/README.md covers it as a take-home. -->

**Phase 3 complete.** **When the participant says "go", READ `phases/phase_4_star_schema.md` and follow it exactly.**
