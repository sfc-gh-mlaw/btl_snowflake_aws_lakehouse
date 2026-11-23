# Phase 1: Connect Snowflake to AWS (3-11 min)

> **RULES**: Present every `📖` block in full. STOP at every marker. Substitute the Phase 0 values for every `<placeholder>`. Never `CREATE OR REPLACE` the three objects in this phase once the trust policy is saved.

---

### 📖 Three connections, one trust policy

| Object | Talks to | Job |
|---|---|---|
| `BTL_GLUE_CAT_INT` (catalog integration) | AWS Glue Iceberg REST endpoint | Discover the raw tables and read their Iceberg metadata |
| `BTL_S3T_CAT_INT` (catalog integration) | Amazon S3 Tables Iceberg REST endpoint | Create namespaces and tables, and commit snapshots. S3 Tables **vends** short-lived data credentials for each table |
| `BTL_EXT_VOL` (external volume) | Your S3 bucket, under `iceberg/` | Read the Glue tables' Parquet files, and write Snowflake-managed Iceberg files |

A catalog integration only reaches the **catalog** (metadata). The data files are in S3, so Snowflake also needs storage access. For Glue that comes from the external volume. For S3 Tables it comes from vended credentials.

All three objects use **the same IAM role** the stack created. Each gets its own **external ID** when it is created, so we create all three first and edit the trust policy **once**.

> 🛑 **STOP** — Wait for **"go"** before executing.

---

**[EXECUTE AFTER "go"]**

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
  ENABLED = TRUE
  COMMENT = 'Better Together Lakehouse: AWS Glue raw layer';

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
  ENABLED = TRUE
  COMMENT = 'Better Together Lakehouse: Amazon S3 Tables gold layer';

CREATE EXTERNAL VOLUME IF NOT EXISTS BTL_EXT_VOL
  STORAGE_LOCATIONS = ((
    NAME = 'btl-s3'
    STORAGE_PROVIDER = 'S3'
    STORAGE_BASE_URL = 's3://<s3_bucket>/iceberg/'
    STORAGE_AWS_ROLE_ARN = 'arn:aws:iam::<aws_account_id>:role/<iam_role_name>' ))
  ALLOW_WRITES = TRUE
  COMMENT = 'Better Together Lakehouse: participant bucket, iceberg/ prefix';
```

Then CoCo reads the trust values:

```sql
DESC CATALOG INTEGRATION BTL_GLUE_CAT_INT;
SELECT 'BTL_GLUE_CAT_INT' AS object_name, "property", "property_value"
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "property" ILIKE '%IAM_USER_ARN%' OR "property" ILIKE '%EXTERNAL_ID%';

DESC CATALOG INTEGRATION BTL_S3T_CAT_INT;
SELECT 'BTL_S3T_CAT_INT' AS object_name, "property", "property_value"
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "property" ILIKE '%IAM_USER_ARN%' OR "property" ILIKE '%EXTERNAL_ID%';

DESC EXTERNAL VOLUME BTL_EXT_VOL;
SELECT 'BTL_EXT_VOL' AS object_name,
       PARSE_JSON("property_value"):STORAGE_AWS_IAM_USER_ARN::STRING AS iam_user_arn,
       PARSE_JSON("property_value"):STORAGE_AWS_EXTERNAL_ID::STRING  AS external_id
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "property" = 'STORAGE_LOCATION_1';
```

**Expected**: an IAM user ARN and an external ID for each of the three objects. The ARN is usually the same user for all three: Snowflake uses one AWS IAM user per account.

CoCo then fills in `aws/trust_policy_template.json` using **only** these results, and shows the participant the complete JSON. List each distinct IAM user ARN once, and all three external IDs.

---

## ⏸ STOP — Paste the trust policy in IAM (~2 min)

1. AWS console → **IAM** → **Roles** → `<iam_role_name>` → **Trust relationships** → **Edit trust policy**.
2. Replace the whole placeholder policy with the JSON CoCo generated → **Update policy**.

> ⚠️ Never "make it work" with `"Principal": {"AWS": "*"}` or by removing the `sts:ExternalId` condition. The external ID is what ties this role to **your** Snowflake objects (confused-deputy protection).
>
> ⚠️ Don't run a CloudFormation stack update after this step: it would reset the trust policy to the placeholder.

> 💡 **Checkpoint** — Policy saved? IAM can take about 10 seconds to propagate. Say **"go"** to verify.

---

**[EXECUTE AFTER "go"]**

```sql
SELECT SYSTEM$VERIFY_CATALOG_INTEGRATION('BTL_GLUE_CAT_INT') AS glue_check;
SELECT SYSTEM$VERIFY_CATALOG_INTEGRATION('BTL_S3T_CAT_INT')  AS s3tables_check;
SELECT SYSTEM$VERIFY_EXTERNAL_VOLUME('BTL_EXT_VOL')          AS ext_vol_check;
```

**Expected**: all three report success.

| Error mentions | Fix |
|---|---|
| `sts:AssumeRole` / not authorized to assume | The trust policy is missing an external ID or IAM user ARN. Regenerate it from the DESC results |
| `glue:` AccessDenied | Region or account in the integration doesn't match the stack outputs |
| `s3tables:` | `<s3tables_bucket>` doesn't match the stack output `TableBucketName` |
| `s3:PutObject` / `ListBucket` | `<s3_bucket>` doesn't match the stack output `S3Bucket` |
| Lake Formation | The account uses Lake Formation permissions for Glue. See README troubleshooting |

> 💡 **Checkpoint** — All three green? This is the most common failure point, so confirm before moving on. Say **"go"**.

---

### Catch-up (only if asked)

Run the three `CREATE` statements and the three `DESC` queries above in one turn, generate the trust JSON, and present the ⏸ manual step. After the participant confirms, run the three `SYSTEM$VERIFY_*` checks.

---

**Phase 1 complete.** **When the participant says "go", READ `phases/phase_2_read_glue.md` and follow it exactly.**
