# Phase 8: Cleanup (after the session)

> **RULES**: Cleanup is destructive. Confirm with the participant before **each** execute step. Drop Snowflake objects first, then delete the stack. Only drop objects whose names start with `BTL_`.

---

### 📖 Why the order matters

1. **Writable catalog-linked databases propagate drops.** Dropping a table in `BTL_GOLD_CLD` deletes it from Amazon S3 Tables. S3 Tables needs `PURGE_ON_DROP_TABLE = TRUE` on the database before it accepts the drop.
2. **`BTL_RAW_CLD` is read-only**, so dropping it only removes the link. The Glue tables are deleted with the stack.
3. **Snowflake-managed Iceberg dims** are dropped like normal tables. Snowflake removes their files after the retention period, and the stack deletion empties the bucket anyway.
4. **The stack** empties the S3 bucket and the table bucket, then deletes them along with Glue, Athena, IAM and the two Secrets Manager secrets (immediately, with no recovery window). It keeps `s3tablescatalog`, the account-wide S3 Tables integration, because other table buckets in the account may use it.

> 🛑 **STOP** — Confirm the participant wants to delete everything from this lab. Wait for **"go"**.

---

**[EXECUTE AFTER "go"]**

```sql
USE ROLE ACCOUNTADMIN;

-- 1. MCP client access
DROP MCP SERVER IF EXISTS BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_MCP;
DROP SECURITY INTEGRATION IF EXISTS BTL_QUICK_OAUTH;
ALTER USER IF EXISTS BTL_AGENTCORE_SVC UNSET AUTHENTICATION POLICY;
DROP USER IF EXISTS BTL_AGENTCORE_SVC;
DROP AUTHENTICATION POLICY IF EXISTS BTL_LAKEHOUSE.CURATED.BTL_AGENTCORE_AUTH_POLICY;
-- Only exist if you did a Phase 6 network-policy step; their integration and user are gone now
DROP NETWORK POLICY IF EXISTS BTL_QUICK_NP;
DROP NETWORK POLICY IF EXISTS BTL_AGENTCORE_NP;
DROP NETWORK RULE IF EXISTS BTL_LAKEHOUSE.CURATED.BTL_QUICK_RULE;
DROP NETWORK RULE IF EXISTS BTL_LAKEHOUSE.CURATED.BTL_AGENTCORE_RULE;
DROP ROLE IF EXISTS BTL_MCP_ROLE;

-- 2. AI objects
DROP AGENT IF EXISTS BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_AGENT;
DROP SEMANTIC VIEW IF EXISTS BTL_LAKEHOUSE.CURATED.BTL_SALES_SV;

-- 3. S3 Tables gold layer (drops propagate to S3 Tables)
ALTER DATABASE IF EXISTS BTL_GOLD_CLD SET PURGE_ON_DROP_TABLE = TRUE;
DROP ICEBERG TABLE IF EXISTS BTL_GOLD_CLD."coffeerus_gold"."gold_sales_by_origin_season";
DROP ICEBERG TABLE IF EXISTS BTL_GOLD_CLD."coffeerus_gold"."fact_bean_sales";
DROP SCHEMA IF EXISTS BTL_GOLD_CLD."coffeerus_gold";
DROP DATABASE IF EXISTS BTL_GOLD_CLD;

-- 4. Managed Iceberg dims + lab database, then the Glue link
DROP DATABASE IF EXISTS BTL_LAKEHOUSE;
DROP DATABASE IF EXISTS BTL_RAW_CLD;

-- 5. Integrations, volume, warehouse
DROP CATALOG INTEGRATION IF EXISTS BTL_S3T_CAT_INT;
DROP CATALOG INTEGRATION IF EXISTS BTL_GLUE_CAT_INT;
-- Only exists if you used the notebook's Git setup (its repository object went with BTL_LAKEHOUSE).
-- Keep it if a Workspace still uses this repo.
DROP API INTEGRATION IF EXISTS BTL_GIT_API;
DROP EXTERNAL VOLUME IF EXISTS BTL_EXT_VOL;
DROP WAREHOUSE IF EXISTS BTL_WH;

SHOW DATABASES LIKE 'BTL%';
SHOW INTEGRATIONS LIKE 'BTL%';
SHOW EXTERNAL VOLUMES LIKE 'BTL%';
```

**Expected**: all three `SHOW` commands return no rows.

If Phase 6 branch A changed your `DEFAULT_ROLE`, CoCo restores the value it recorded, with your OK: `ALTER USER IDENTIFIER($btl_me) SET DEFAULT_ROLE = <original>;`. Do this before `DROP ROLE` if you're cleaning up in a new session.

---

## ⏸ STOP — AWS cleanup (~5 min)

1. **Branch A only**: in AWS Quick → **Connectors**, delete the `CoffeeRUs Lakehouse` connector.
2. **Branch B only**: in CloudShell:
   ```bash
   GW=$(aws bedrock-agentcore-control list-gateways --query "items[?name=='btl-lakehouse-gateway'].gatewayId" --output text)
   for T in $(aws bedrock-agentcore-control list-gateway-targets --gateway-identifier "$GW" --query 'items[].targetId' --output text); do
     aws bedrock-agentcore-control delete-gateway-target --gateway-identifier "$GW" --target-id "$T"; done
   sleep 10
   aws bedrock-agentcore-control delete-gateway --gateway-identifier "$GW"
   aws bedrock-agentcore-control delete-api-key-credential-provider --name btl-lakehouse-snowflake-pat
   ```
3. **CloudFormation**: delete the pre-work stack. Its seed function empties the S3 bucket and the S3 table bucket first, so the delete completes in one go.

> 💡 **Checkpoint** — Stack status `DELETE_COMPLETE`? The lab is fully removed.

---

## Troubleshooting reference

| Symptom | Likely cause | Fix |
|---|---|---|
| `SYSTEM$VERIFY_*` fails with `sts:AssumeRole` | The trust policy is missing an external ID or IAM user ARN | Re-run the Phase 1 DESC queries and regenerate the trust JSON |
| Trust worked, then broke | An integration or the volume was re-created, so it has a new external ID, or a stack update reset the trust | Update the trust policy again |
| No tables in `BTL_RAW_CLD` | Glue permissions, Lake Formation mode, or the stack didn't seed | `SYSTEM$CATALOG_LINK_STATUS('BTL_RAW_CLD')`, then stack output `RawRowCounts` |
| `invalid identifier` on CLD columns | Unquoted or uppercase Glue / S3 Tables names | Quote them: `"coffeerus_raw"."bean_sales_transactions"`, `"net_revenue"` |
| CTAS fails in `BTL_GOLD_CLD` | [Not supported for S3 Tables](https://docs.snowflake.com/en/user-guide/tables-iceberg-configure-catalog-integration-rest-s3tables#limitations) | Create the table with columns, then `INSERT` |
| `DROP ICEBERG TABLE` fails in `BTL_GOLD_CLD` | Purge not enabled | `ALTER DATABASE BTL_GOLD_CLD SET PURGE_ON_DROP_TABLE = TRUE` |
| Athena can't see `s3tablescatalog` | The integration with AWS analytics services is off | **S3** → **Table buckets** → **Enable integration** |
| Stack delete stuck on the S3 or table bucket | Objects were added after the seed function ran | Empty the bucket or table bucket manually, then retry the delete |
| Agent answer doesn't match the SQL | Season derived from dates, or a join fan-out | See the Phase 5 FAIL table |

---

**Phase 8 complete.**
