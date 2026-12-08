# Phase 5: Semantic view + Cortex Agent: the agent must match the SQL (27-34 min)

> **RULES**: Present every `📖` block in full. STOP at every marker. This is the lab's **pass gate**. Declare PASS only if every number matches.

---

### 📖 Why AI needs a semantic view

An open lakehouse only helps AI if the AI's answer is the **same number** as the governed SQL answer.

- A **semantic view** is a Horizon Catalog object that gives tables business meaning: how they join, what each metric means, and the words people actually use. Cortex Analyst, the text-to-SQL tool inside the agent, reads it to write correct SQL.
- **Defined once.** `season` is the campaign season on each sale, never derived from the date. `total_net_revenue` and `total_units_sold` are defined a single time, so every tool uses the same formula.
- **Verified query.** The golden question is stored as a business-approved query, so the agent reuses known-good SQL.

The pass gate checks the agent against **plain SQL over the Glue raw layer**, which uses none of these objects.

The semantic view spans two Iceberg homes: the S3 Tables fact through `BTL_GOLD_CLD`, and the Snowflake-managed dims. Horizon policies on those tables still apply when the agent queries them.

> 🛑 **STOP** — Wait for **"go"** before executing.

---

**[EXECUTE AFTER "go"]**

```sql
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE BTL_WH;
USE SCHEMA BTL_LAKEHOUSE.CURATED;

-- Cortex Analyst needs unquoted column names, so a thin view renames the S3 Tables
-- columns. The data stays in the S3 Tables table; the view holds no copy.
CREATE OR REPLACE VIEW FACT_BEAN_SALES_V
  COMMENT = 'CoffeeRUs bean sales: view over the Iceberg fact table in Amazon S3 Tables'
AS
SELECT "transaction_id" AS transaction_id, "transaction_date" AS transaction_date,
       "coffee_key" AS coffee_key, "age_group" AS age_group, "season" AS season,
       "sales_channel" AS sales_channel, "units_sold" AS units_sold,
       "gross_revenue" AS gross_revenue, "net_revenue" AS net_revenue
FROM BTL_GOLD_CLD."coffeerus_gold"."fact_bean_sales";

CREATE OR REPLACE SEMANTIC VIEW BTL_SALES_SV
  TABLES (
    sales AS BTL_LAKEHOUSE.CURATED.FACT_BEAN_SALES_V
      COMMENT = 'One row per CoffeeRUs bean sale. Iceberg in Amazon S3 Tables.',
    coffee AS BTL_LAKEHOUSE.CURATED.DIM_COFFEE PRIMARY KEY (coffee_key)
      COMMENT = 'Bean type, origin and roast level. Snowflake-managed Iceberg.',
    customer AS BTL_LAKEHOUSE.CURATED.DIM_CUSTOMER PRIMARY KEY (age_group)
      COMMENT = 'Customer age segments. Snowflake-managed Iceberg.',
    dates AS BTL_LAKEHOUSE.CURATED.DIM_DATE PRIMARY KEY (date_key)
      COMMENT = 'Calendar days. Snowflake-managed Iceberg.' )
  RELATIONSHIPS (
    sales_to_coffee   AS sales (coffee_key)       REFERENCES coffee,
    sales_to_customer AS sales (age_group)        REFERENCES customer,
    sales_to_date     AS sales (transaction_date) REFERENCES dates )
  FACTS (
    sales.net_revenue_amount   AS sales.net_revenue,
    sales.gross_revenue_amount AS sales.gross_revenue,
    sales.units                AS sales.units_sold )
  DIMENSIONS (
    sales.season AS sales.season
      WITH SYNONYMS ('campaign season', 'selling season')
      COMMENT = 'Campaign season recorded on each sale: Spring, Summer, Fall or Winter',
    sales.sales_channel AS sales.sales_channel WITH SYNONYMS ('channel'),
    sales.transaction_date AS sales.transaction_date,
    coffee.origin AS coffee.origin WITH SYNONYMS ('bean origin', 'country of origin', 'coffee origin'),
    coffee.origin_region AS coffee.origin_region,
    coffee.bean_type AS coffee.bean_type WITH SYNONYMS ('bean type', 'variety'),
    coffee.roast_level AS coffee.roast_level,
    customer.age_group AS customer.age_group,
    customer.life_stage AS customer.life_stage,
    dates.day_name AS dates.day_name )
  METRICS (
    sales.total_net_revenue AS SUM(sales.net_revenue_amount)
      WITH SYNONYMS ('net revenue', 'net sales') COMMENT = 'Sum of net revenue in USD',
    sales.total_gross_revenue AS SUM(sales.gross_revenue_amount) WITH SYNONYMS ('gross revenue'),
    sales.total_units_sold AS SUM(sales.units) WITH SYNONYMS ('units sold', 'units', 'volume'),
    sales.transaction_count AS COUNT(sales.transaction_id) )
  COMMENT = 'Better Together Lakehouse: S3 Tables fact + Snowflake-managed Iceberg dims'
  AI_SQL_GENERATION 'Season always means the season dimension on sales (a campaign attribute). Never derive season from transaction_date. Round revenue to 2 decimal places and order results by net revenue descending.'
  AI_VERIFIED_QUERIES (
    golden_summer_revenue_by_origin AS (
      QUESTION 'What were Summer net revenue and units sold by bean origin?'
      ONBOARDING_QUESTION TRUE
      SQL 'WITH __sales AS (SELECT coffee_key, season, net_revenue AS net_revenue_amount, units_sold AS units FROM BTL_LAKEHOUSE.CURATED.FACT_BEAN_SALES_V), __coffee AS (SELECT coffee_key, origin FROM BTL_LAKEHOUSE.CURATED.DIM_COFFEE) SELECT c.origin, ROUND(SUM(s.net_revenue_amount), 2) AS net_revenue, SUM(s.units) AS units_sold FROM __sales AS s JOIN __coffee AS c ON s.coffee_key = c.coffee_key WHERE s.season = ''Summer'' GROUP BY c.origin ORDER BY net_revenue DESC'
    ) );

SELECT * FROM SEMANTIC_VIEW(
  BTL_SALES_SV
  DIMENSIONS coffee.origin
  METRICS sales.total_net_revenue, sales.total_units_sold
  WHERE sales.season = 'Summer' )
ORDER BY total_net_revenue DESC;
```

**Expected**: 8 rows, with Jamaica 15,392.22 / 1,049 at the top.

---

### 📖 The Cortex Agent

A **Cortex Agent** plans how to answer a question and calls tools. This agent has one tool, Cortex Analyst over `BTL_SALES_SV`, and runs its SQL on `BTL_WH`. CoCo calls it with `SNOWFLAKE.CORTEX.DATA_AGENT_RUN`. The written answer is in the `text` content, and the SQL it generated is in `tool_use`.

The agent's **comment** matters in Phase 6: MCP clients such as Quick and AgentCore read it to decide when to call this agent.

> 🛑 **STOP** — Wait for **"go"** before executing.

---

**[EXECUTE AFTER "go"]**

```sql
USE ROLE ACCOUNTADMIN;
USE SCHEMA BTL_LAKEHOUSE.CURATED;

CREATE OR REPLACE AGENT BTL_LAKEHOUSE_AGENT
  COMMENT = 'Answers CoffeeRUs bean sales questions (net and gross revenue, units, transactions by origin, region, bean type, roast, season, channel, age group, date) from the AWS open lakehouse. Not for inventory or suppliers.'
  PROFILE = '{"display_name": "CoffeeRUs Lakehouse Analyst"}'
  FROM SPECIFICATION
  $$
  models:
    orchestration: auto
  instructions:
    response: "Answer with a table of origin, net revenue (2 decimals) and units sold, ordered by net revenue descending. State the total net revenue and total units at the end."
    orchestration: "Use the coffeerus_sales tool for every sales question."
    sample_questions:
      - question: "What were Summer net revenue and units sold by bean origin?"
  tools:
    - tool_spec:
        type: "cortex_analyst_text_to_sql"
        name: "coffeerus_sales"
        description: "CoffeeRUs bean sales: net and gross revenue, units sold and transactions by origin, region, bean type, roast level, season, channel, age group and date."
  tool_resources:
    coffeerus_sales:
      semantic_view: "BTL_LAKEHOUSE.CURATED.BTL_SALES_SV"
      execution_environment:
        type: "warehouse"
        warehouse: "BTL_WH"
  $$;

WITH run AS (
  SELECT TRY_PARSE_JSON(SNOWFLAKE.CORTEX.DATA_AGENT_RUN(
    'BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_AGENT',
    $${"messages": [{"role": "user", "content": [
        {"type": "text", "text": "What were Summer net revenue and units sold by bean origin?"}]}]}$$
  )) AS resp )
SELECT c.value:type::STRING AS content_type,
       COALESCE(c.value:text::STRING,
                TO_JSON(c.value:tool_result:content[0]:json:result_set:data),
                c.value:tool_use:input:sql::STRING) AS content
FROM run, LATERAL FLATTEN(INPUT => run.resp:content) c
WHERE c.value:type::STRING IN ('text', 'tool_use', 'tool_result');
```

CoCo presents the agent's `text` answer. The `tool_result` row holds the agent's full result set, one `[origin, net revenue, units]` row per origin, and the pass gate compares against it. If there are no rows, CoCo shows `run.resp`, including any `warnings`.

**Optional**: in Snowsight → **AI** → **Agent Studio** → **CoffeeRUs Lakehouse Analyst**, ask the same question in the playground.

> 💡 **Checkpoint** — Is the agent's answer on screen? Say **"go"** to run the pass gate.

---

### 📖 The pass gate

The reference answer is **plain SQL over the Glue raw layer**, the table Athena wrote, read zero-copy through `BTL_RAW_CLD`. It doesn't use the semantic view, the fact table or the dims.

**PASS** only if all of these hold:
1. The same **8 origins**.
2. Net revenue equal to the cent for every origin.
3. Units sold equal for every origin.
4. Totals of **79,153.77** and **6,263**.

**[EXECUTE AFTER "go"]**

```sql
USE WAREHOUSE BTL_WH;
SELECT "coffee_bean_origin" AS origin, ROUND(SUM("net_revenue"), 2) AS net_revenue, SUM("units_sold") AS units_sold
FROM BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions" WHERE "season" = 'Summer' GROUP BY origin
UNION ALL
SELECT 'TOTAL', ROUND(SUM("net_revenue"), 2), SUM("units_sold")
FROM BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions" WHERE "season" = 'Summer'
ORDER BY net_revenue DESC;
```

CoCo puts the agent's numbers and the SQL numbers side by side with a `match` column, then states **PASS** or **FAIL**. On FAIL it shows the rows that don't match.

| FAIL because… | Check |
|---|---|
| The agent returned no rows | Its SQL filtered on dates instead of `season`. Check `AI_SQL_GENERATION` |
| Agent totals are too high | A join fanned out. DIM_COFFEE must have 178 unique `coffee_key` values |
| Agent totals are too low | The fact table has fewer than 1,000 rows. Re-run Phase 4 Step B |

> 💡 **Checkpoint** — PASS? Say **"go"** for Phase 6, where an AWS agent asks the same question.

---

### Catch-up (only if asked)

Run the semantic view, the agent and the pass gate SQL in one turn, then compare.

---

**Phase 5 complete.** **When the participant says "go", READ `phases/phase_6_mcp.md` and follow it exactly.**
