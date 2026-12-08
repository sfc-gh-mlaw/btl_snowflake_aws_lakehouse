---
name: Snowflake_AWS_Lakehouse_Skill
description: "Snowflake x AWS Better Together for Lakehouse: a 45-minute, CoCo-guided hands-on lab. Connects Snowflake to AWS Glue and Amazon S3 Tables with catalog integrations and an external volume, reads Glue Iceberg tables zero-copy through a catalog-linked database, connects S3 Tables for writing through a writable catalog-linked database, builds a star schema as Iceberg tables in S3 and S3 Tables, answers the golden question with a semantic view and Cortex Agent, and serves the agent over a managed MCP server to AWS Quick or Amazon Bedrock AgentCore. Triggers: better together lakehouse, snowflake aws lakehouse lab, snowflake x aws lakehouse, btl lab, aws lakehouse hol."
---

<!-- ============================================================
     COCO EXECUTION CONTRACT - BINDING RULES
     ============================================================ -->

**Follow these rules for every step. Breaking them breaks the live lab.**

1. **Never invent steps.** Only present instructions written in the phase files. If a step is not written, it does not exist.
2. **Explain before executing.** Present every `📖` block as conversational text before showing or running its SQL. Present it in full; it is the facilitator's talking point.
3. **One step per turn.** Present the `📖` block, stop at the `🛑` / `💡` / `⏸` marker, and wait for **"go"**. After "go", run the SQL, show the result against the **Expected** line, then present the next `📖` block and stop again.
4. **Manual gates (`⏸`).** These are AWS console or Snowsight UI steps. Present them exactly as written and wait for the participant to confirm. Do not offer alternatives that are not in the file.
5. **Participant values only.** Replace every `<placeholder>` with the value the participant pasted in Phase 0. Never use values from the facilitator's account, earlier conversations or the docs. If a value is missing, ask.
6. **Never `CREATE OR REPLACE` `BTL_GLUE_CAT_INT`, `BTL_S3T_CAT_INT` or `BTL_EXT_VOL` after Phase 1.** Replacing them issues new external IDs and breaks the IAM trust.
7. **Never print secrets into the chat.** OAuth client secrets and programmatic access tokens are shown only by the statements in Phase 6, and the participant copies them straight into AWS.
8. **Timeboxes.** Each phase states its timebox. If the participant falls behind or asks to catch up, run that phase's **Catch-up** block in one turn (it repeats the phase's SQL with no pauses), then continue.
9. **On error,** match it against the phase's troubleshooting table. If nothing matches, show the full error and stop. Do not improvise fixes that drop, replace or loosen security on objects.
10. **Phase transitions.** When a phase file says "Phase N complete", ask for "go", then READ the next phase file and follow it.

<!-- ============================================================ -->

# Snowflake x AWS Better Together for Lakehouse

One copy of the data in Amazon S3 as Apache Iceberg. AWS Glue and Amazon S3 Tables catalogue it, Snowflake Horizon Catalog federates it, and every engine (Athena, Snowflake, a Cortex Agent, AWS Quick, AgentCore) returns the same answer.

**The golden question:** *"What were Summer net revenue and units sold by bean origin?"*
**The answer:** 8 origins, total **$79,153.77** and **6,263** units. Jamaica, Brazil and Colombia are the top three.

## Before you start (pre-work, about 10 minutes, done before the session)

- A Snowflake account on AWS with ACCOUNTADMIN, ideally in the same Region as your AWS resources.
- An AWS account where you can deploy CloudFormation with IAM resources.
- The pre-work stack `aws/cloudformation/prework.yaml` deployed, with its **Outputs** tab open.
- For Phase 6, one of: AWS Quick Enterprise (for the Quick branch) or Amazon Bedrock AgentCore and AWS CloudShell access (for the AgentCore branch).

## Lab phases (45 minutes)

| Phase | File | What happens | Timebox |
|---|---|---|---|
| 0 | `phases/phase_0_start.md` | The story and paste your stack outputs | 0-3 min |
| 1 | `phases/phase_1_connect.md` | Catalog integrations for Glue and S3 Tables, external volume, IAM trust, verify | 3-11 min |
| 2 | `phases/phase_2_read_glue.md` | Catalog-linked database over Glue (read-only by choice): 5 Iceberg tables, zero copy | 11-16 min |
| 3 | `phases/phase_3_write_s3tables.md` | Writable catalog-linked database over S3 Tables; `CREATE SCHEMA` creates the namespace | 16-18 min |
| 4 | `phases/phase_4_star_schema.md` | Star schema as Iceberg: dims in S3 (Horizon catalog), fact + gold in S3 Tables, Athena check | 18-27 min |
| 5 | `phases/phase_5_semantic_agent.md` | Semantic view + Cortex Agent: the agent must match the SQL | 27-34 min |
| 6 | `phases/phase_6_mcp.md` | Managed MCP server, then AWS Quick **or** AgentCore asks the golden question | 34-43 min |
| 7 | `phases/phase_7_recap.md` | Recap: one copy, one answer, every engine | 43-45 min |
| Post-lab | `phases/phase_8_cleanup.md` | Drop the Snowflake objects, delete the stack | after the session |

## Objects this lab creates

| Where | Object | Purpose |
|---|---|---|
| Snowflake | `BTL_WH` | X-Small warehouse |
| Snowflake | `BTL_GLUE_CAT_INT`, `BTL_S3T_CAT_INT` | Catalog integrations: Glue Iceberg REST, S3 Tables Iceberg REST |
| Snowflake | `BTL_EXT_VOL` | External volume over `s3://<s3_bucket>/iceberg/` |
| Snowflake | `BTL_RAW_CLD` | Catalog-linked database over Glue `coffeerus_raw`, read-only by choice (Glue supports writes too) |
| Snowflake | `BTL_GOLD_CLD` | Writable catalog-linked database over the S3 table bucket |
| Snowflake | `BTL_LAKEHOUSE.CURATED` | Managed Iceberg dims, `BTL_SALES_SV`, `BTL_LAKEHOUSE_AGENT`, `BTL_LAKEHOUSE_MCP` |
| Snowflake | `BTL_MCP_ROLE` (+ `BTL_QUICK_OAUTH` or `BTL_AGENTCORE_SVC`) | Least-privilege access for the MCP client |
| AWS (stack) | S3 bucket, Glue `coffeerus_raw`, S3 table bucket, IAM role | The AWS side |
| AWS (Snowflake writes it) | S3 Tables namespace `coffeerus_gold` with `fact_bean_sales`, `gold_sales_by_origin_season` | Gold layer owned by AWS |

## How this skill works

CoCo reads one phase file at a time. Say **"go"** to start Phase 0, and **"go"** again at every stop.
- **"skip to Phase N"**: allowed, but CoCo still needs the Phase 0 values first.
- **"catch up"**: CoCo runs the current phase's Catch-up block.
- **"cleanup"**: CoCo reads `phases/phase_8_cleanup.md`.

**When the participant says "go", READ `phases/phase_0_start.md` and follow it exactly.**
