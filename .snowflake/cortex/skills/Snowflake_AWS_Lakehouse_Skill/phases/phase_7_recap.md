# Phase 7: Recap (43-45 min)

> **RULES**: Present the `📖` block in full, then stop.

---

### 📖 One copy, one answer, every engine

| Layer | Objects | Home | Catalog of record |
|---|---|---|---|
| Raw | 5 Iceberg tables in `coffeerus_raw` | Your S3 bucket, `iceberg/raw/` | AWS Glue |
| Read path | `BTL_RAW_CLD` (read-only by choice; Glue links can be writable) | Snowflake Horizon Catalog | links to Glue |
| Dimensions | `DIM_COFFEE`, `DIM_CUSTOMER`, `DIM_DATE` | Your S3 bucket, `iceberg/managed/` | Snowflake Horizon |
| Write path | `BTL_GOLD_CLD` (writable) | Snowflake Horizon Catalog | links to S3 Tables |
| Fact + gold | `fact_bean_sales`, `gold_sales_by_origin_season` | Amazon S3 Tables | Amazon S3 Tables |
| AI | `BTL_SALES_SV`, `BTL_LAKEHOUSE_AGENT`, `BTL_LAKEHOUSE_MCP` | Snowflake | Snowflake |

**Same number everywhere**: plain SQL on Glue raw, Athena on S3 Tables, the semantic view, the Cortex Agent, and AWS Quick or AgentCore over MCP all returned **$79,153.77 / 6,263 units** for Summer.

**What didn't happen**:
- no data was loaded into Snowflake storage
- no export job wrote files for Athena
- no connector was installed on either side
- no AWS agent got raw SQL access

**Three things to tell customers**:
1. **Horizon Catalog is the interoperability layer.** It federates Glue and S3 Tables next to Snowflake-managed Iceberg, giving one place to discover, govern and query.
2. **Pick the catalog of record per table.** Glue for AWS-produced raw data. S3 Tables when the AWS team owns the lifecycle and wants AWS-native maintenance. Snowflake-managed Iceberg when Snowflake produces the data.
3. **Governed AI, reachable from AWS.** The semantic view fixes the definitions, the agent answers through it, and the managed MCP server exposes only that agent to Quick, AgentCore or any MCP client. Horizon policies govern every query through Snowflake. Athena reads the same files under IAM and Lake Formation, so keep both policy planes aligned.

**Go deeper after the session**: `extras/README.md` lists optional follow-ons.

**Clean up**: say **"cleanup"** after the session, or follow `phases/phase_8_cleanup.md`. It drops the Snowflake objects first, then deletes the CloudFormation stack.

---

**Phase 7 complete. The lab is finished.**
