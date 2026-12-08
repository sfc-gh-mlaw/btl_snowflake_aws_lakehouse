-- ============================================================
-- Snowflake x AWS Better Together for Lakehouse: manual walkthrough
-- GENERATED from .snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/*.md by tools/build_walkthrough.py. Don't edit by hand.
-- Run in a Snowsight SQL worksheet as ACCOUNTADMIN, one block at a time, in order.
-- Replace every <placeholder> with the value from the stack output CoCoLabValues:
--   <aws_account_id> <aws_region> <s3_bucket> <s3tables_bucket> <iam_role_name>
-- Manual steps (IAM trust policy, Athena, Quick, CloudShell) are in the README
-- and in the phase files; this file holds the SQL only. Blocks marked 'only if' are conditional.
-- For a guided, runnable version, use notebooks/btl_lakehouse_manual.ipynb.
-- ============================================================


-- ============================================================
-- Phase 1: Connect Snowflake to AWS (3-11 min)
-- Source: .snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_1_connect.md
-- ============================================================

-- [Phase 1 · block 1 · 📖 Three connections, one trust policy]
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

-- [Phase 1 · block 2 · 📖 Three connections, one trust policy]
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

-- [Phase 1 · block 3 · ⏸ STOP — Paste the trust policy in IAM (~2 min)]
SELECT SYSTEM$VERIFY_CATALOG_INTEGRATION('BTL_GLUE_CAT_INT') AS glue_check;
SELECT SYSTEM$VERIFY_CATALOG_INTEGRATION('BTL_S3T_CAT_INT')  AS s3tables_check;
SELECT SYSTEM$VERIFY_EXTERNAL_VOLUME('BTL_EXT_VOL')          AS ext_vol_check;

-- ============================================================
-- Phase 2: Read AWS Glue Iceberg in place (11-16 min)
-- Source: .snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_2_read_glue.md
-- ============================================================

-- [Phase 2 · block 1 · 📖 What is a catalog-linked database?]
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

-- [Phase 2 · block 2 · 📖 What is a catalog-linked database?]
SELECT f.value:errorCode::STRING AS error_code, f.value:errorMessage::STRING AS error_message
FROM (SELECT PARSE_JSON(SYSTEM$CATALOG_LINK_STATUS('BTL_RAW_CLD')) AS s),
     LATERAL FLATTEN(INPUT => s, PATH => 'failureDetails', OUTER => TRUE) f;

-- [Phase 2 · block 3 · 📖 What is a catalog-linked database?]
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

-- ============================================================
-- Phase 3: Connect Amazon S3 Tables for writing (16-18 min)
-- Source: .snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_3_write_s3tables.md
-- ============================================================

-- [Phase 3 · block 1 · 📖 A writable catalog-linked database]
USE ROLE ACCOUNTADMIN;
CREATE DATABASE IF NOT EXISTS BTL_GOLD_CLD
  LINKED_CATALOG = ( CATALOG = 'BTL_S3T_CAT_INT', ALLOWED_WRITE_OPERATIONS = ALL )
  COMMENT = 'Better Together Lakehouse: writable link to the S3 Tables gold bucket';

-- [Phase 3 · block 2 · 📖 A writable catalog-linked database]
USE ROLE ACCOUNTADMIN;

SELECT SYSTEM$GET_CATALOG_LINKED_DATABASE_CONFIG('BTL_GOLD_CLD') AS gold_cld_config;

CREATE SCHEMA IF NOT EXISTS BTL_GOLD_CLD."coffeerus_gold";

SHOW SCHEMAS IN DATABASE BTL_GOLD_CLD;
SELECT SYSTEM$CATALOG_LINK_STATUS('BTL_GOLD_CLD') AS link_status;

-- ============================================================
-- Phase 4: Star schema as Iceberg, in two homes (18-27 min)
-- Source: .snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_4_star_schema.md
-- ============================================================

-- [Phase 4 · block 1 · 📖 The model]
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

-- [Phase 4 · block 2 · 📖 Step B: writing into Amazon S3 Tables]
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

-- [Phase 4 · block 3 · ⏸ STOP — Athena reads what Snowflake wrote (~1 min)]
SELECT origin, sum(net_revenue) AS net_revenue, sum(units_sold) AS units_sold
FROM "s3tablescatalog/<s3tables_bucket>"."coffeerus_gold"."gold_sales_by_origin_season"
WHERE season = 'Summer' GROUP BY origin ORDER BY net_revenue DESC;

-- ============================================================
-- Phase 5: Semantic view + Cortex Agent: the agent must match the SQL (27-34 min)
-- Source: .snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_5_semantic_agent.md
-- ============================================================

-- [Phase 5 · block 1 · 📖 Why AI needs a semantic view]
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

-- [Phase 5 · block 2 · 📖 The Cortex Agent]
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

-- [Phase 5 · block 3 · 📖 The pass gate]
USE WAREHOUSE BTL_WH;
SELECT "coffee_bean_origin" AS origin, ROUND(SUM("net_revenue"), 2) AS net_revenue, SUM("units_sold") AS units_sold
FROM BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions" WHERE "season" = 'Summer' GROUP BY origin
UNION ALL
SELECT 'TOTAL', ROUND(SUM("net_revenue"), 2), SUM("units_sold")
FROM BTL_RAW_CLD."coffeerus_raw"."bean_sales_transactions" WHERE "season" = 'Summer'
ORDER BY net_revenue DESC;

-- ============================================================
-- Phase 6: Act from AWS through a Snowflake-managed MCP server (34-43 min)
-- Source: .snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_6_mcp.md
-- ============================================================

-- [Phase 6 · block 1 · 📖 One governed tool for every AWS agent]
USE ROLE ACCOUNTADMIN;
USE SCHEMA BTL_LAKEHOUSE.CURATED;

CREATE OR REPLACE MCP SERVER BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_MCP
  FROM SPECIFICATION $$
  tools:
    - title: "CoffeeRUs Lakehouse Analyst"
      name: "coffeerus_lakehouse_analyst"
      type: "CORTEX_AGENT_RUN"
      identifier: "BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_AGENT"
      description: "Answers CoffeeRUs bean sales questions: net and gross revenue, units and transactions by bean origin, region, bean type, roast, season, channel, age group and date. Data is Apache Iceberg on AWS (S3 Tables + S3)."
  $$;

CREATE ROLE IF NOT EXISTS BTL_MCP_ROLE COMMENT = 'Better Together Lakehouse: MCP clients (Quick / AgentCore)';
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON WAREHOUSE BTL_WH TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON DATABASE BTL_LAKEHOUSE TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON SCHEMA BTL_LAKEHOUSE.CURATED TO ROLE BTL_MCP_ROLE;
GRANT SELECT ON ALL ICEBERG TABLES IN SCHEMA BTL_LAKEHOUSE.CURATED TO ROLE BTL_MCP_ROLE;
GRANT SELECT ON VIEW BTL_LAKEHOUSE.CURATED.FACT_BEAN_SALES_V TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON DATABASE BTL_GOLD_CLD TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON SCHEMA BTL_GOLD_CLD."coffeerus_gold" TO ROLE BTL_MCP_ROLE;
GRANT SELECT ON ALL ICEBERG TABLES IN SCHEMA BTL_GOLD_CLD."coffeerus_gold" TO ROLE BTL_MCP_ROLE;
GRANT SELECT ON SEMANTIC VIEW BTL_LAKEHOUSE.CURATED.BTL_SALES_SV TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON AGENT BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_AGENT TO ROLE BTL_MCP_ROLE;
GRANT USAGE ON MCP SERVER BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_MCP TO ROLE BTL_MCP_ROLE;

DESCRIBE MCP SERVER BTL_LAKEHOUSE.CURATED.BTL_LAKEHOUSE_MCP;

-- Account host for MCP clients: org-account with hyphens, never underscores
SELECT LOWER(CURRENT_ORGANIZATION_NAME() || '-' || REPLACE(CURRENT_ACCOUNT_NAME(), '_', '-'))
         || '.snowflakecomputing.com' AS account_host,
       'https://' || account_host || '/api/v2/databases/BTL_LAKEHOUSE/schemas/CURATED/mcp-servers/BTL_LAKEHOUSE_MCP' AS mcp_server_url;

-- [Phase 6 · block 2 · 📖 Pre-flight: does your account have a network policy?]
SHOW PARAMETERS LIKE 'NETWORK_POLICY' IN ACCOUNT;

-- [Phase 6 · block 3 · 📖 How Quick signs in]
USE ROLE ACCOUNTADMIN;

CREATE SECURITY INTEGRATION IF NOT EXISTS BTL_QUICK_OAUTH
  TYPE = OAUTH
  ENABLED = TRUE
  OAUTH_CLIENT = CUSTOM
  OAUTH_CLIENT_TYPE = 'CONFIDENTIAL'
  OAUTH_REDIRECT_URI = 'https://<quick_region>.quicksight.aws.amazon.com/sn/oauthcallback'
  OAUTH_ISSUE_REFRESH_TOKENS = TRUE
  OAUTH_REFRESH_TOKEN_VALIDITY = 86400
  PRE_AUTHORIZED_ROLES_LIST = ('BTL_MCP_ROLE')
  COMMENT = 'Better Together Lakehouse: AWS Quick MCP connector';

SET btl_me = CURRENT_USER();
GRANT ROLE BTL_MCP_ROLE TO USER IDENTIFIER($btl_me);

DESC USER IDENTIFIER($btl_me);
SELECT "value" AS default_role FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())) WHERE "property" = 'DEFAULT_ROLE';

-- [Phase 6 · block 4 · 📖 How Quick signs in]
SELECT PARSE_JSON(SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('BTL_QUICK_OAUTH')):OAUTH_CLIENT_ID::STRING       AS client_id,
       PARSE_JSON(SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('BTL_QUICK_OAUTH')):OAUTH_CLIENT_SECRET::STRING   AS client_secret_1,
       PARSE_JSON(SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('BTL_QUICK_OAUTH')):OAUTH_CLIENT_SECRET_2::STRING AS client_secret_2;

-- [Phase 6 · block 5 · Network policy (branch A, only if the pre-flight found an account network policy)]
CREATE NETWORK RULE IF NOT EXISTS BTL_LAKEHOUSE.CURATED.BTL_QUICK_RULE
  TYPE = IPV4 MODE = INGRESS VALUE_LIST = ('0.0.0.0/0')
  COMMENT = 'Better Together Lakehouse: AWS Quick token traffic, scoped to BTL_QUICK_OAUTH only';
CREATE NETWORK POLICY IF NOT EXISTS BTL_QUICK_NP
  ALLOWED_NETWORK_RULE_LIST = ('BTL_LAKEHOUSE.CURATED.BTL_QUICK_RULE')
  COMMENT = 'Better Together Lakehouse: applies to BTL_QUICK_OAUTH only';
ALTER SECURITY INTEGRATION BTL_QUICK_OAUTH SET NETWORK_POLICY = BTL_QUICK_NP;

-- [Phase 6 · block 6 · Network policy (branch A, only if the pre-flight found an account network policy)]
SELECT DISTINCT client_ip
FROM TABLE(SNOWFLAKE.INFORMATION_SCHEMA.LOGIN_HISTORY(TIME_RANGE_START => DATEADD(hour, -2, CURRENT_TIMESTAMP())))
WHERE is_success = 'YES' AND first_authentication_factor = 'OAUTH_ACCESS_TOKEN';

-- [Phase 6 · block 7 · 📖 How AgentCore signs in]
USE ROLE ACCOUNTADMIN;

CREATE USER IF NOT EXISTS BTL_AGENTCORE_SVC
  TYPE = SERVICE
  DEFAULT_ROLE = BTL_MCP_ROLE
  DEFAULT_WAREHOUSE = BTL_WH
  COMMENT = 'Better Together Lakehouse: AgentCore Gateway outbound identity';
GRANT ROLE BTL_MCP_ROLE TO USER BTL_AGENTCORE_SVC;

CREATE AUTHENTICATION POLICY IF NOT EXISTS BTL_LAKEHOUSE.CURATED.BTL_AGENTCORE_AUTH_POLICY
  AUTHENTICATION_METHODS = ('PROGRAMMATIC_ACCESS_TOKEN')
  PAT_POLICY = ( NETWORK_POLICY_EVALUATION = ENFORCED_NOT_REQUIRED )
  COMMENT = 'Lab only: PAT without a mandatory network policy, for this service user';
-- UNSET first, so this block is safe to re-run (a user can hold only one authentication policy)
ALTER USER BTL_AGENTCORE_SVC UNSET AUTHENTICATION POLICY;
ALTER USER BTL_AGENTCORE_SVC SET AUTHENTICATION POLICY BTL_LAKEHOUSE.CURATED.BTL_AGENTCORE_AUTH_POLICY;

-- [Phase 6 · block 8 · 📖 How AgentCore signs in]
ALTER USER BTL_AGENTCORE_SVC ADD PROGRAMMATIC ACCESS TOKEN BTL_AGENTCORE_PAT
  ROLE_RESTRICTION = 'BTL_MCP_ROLE'
  DAYS_TO_EXPIRY = 30
  COMMENT = 'Better Together Lakehouse: AgentCore Gateway outbound';

-- [Phase 6 · block 9 · Network policy (branch B, only if the pre-flight found an account network policy)]
SELECT event_timestamp, client_ip, error_message
FROM TABLE(SNOWFLAKE.INFORMATION_SCHEMA.LOGIN_HISTORY_BY_USER(USER_NAME => 'BTL_AGENTCORE_SVC',
     TIME_RANGE_START => DATEADD(minute, -30, CURRENT_TIMESTAMP())))
ORDER BY event_timestamp DESC LIMIT 5;

-- [Phase 6 · block 10 · Network policy (branch B, only if the pre-flight found an account network policy)]
CREATE NETWORK RULE IF NOT EXISTS BTL_LAKEHOUSE.CURATED.BTL_AGENTCORE_RULE
  TYPE = IPV4 MODE = INGRESS VALUE_LIST = ('<ec2_range_1>', '<ec2_range_2>')
  COMMENT = 'Better Together Lakehouse: AgentCore Gateway (EC2 ranges in this Region)';
CREATE NETWORK POLICY IF NOT EXISTS BTL_AGENTCORE_NP
  ALLOWED_NETWORK_RULE_LIST = ('BTL_LAKEHOUSE.CURATED.BTL_AGENTCORE_RULE')
  COMMENT = 'Better Together Lakehouse: applies to BTL_AGENTCORE_SVC only';
ALTER USER BTL_AGENTCORE_SVC SET NETWORK_POLICY = BTL_AGENTCORE_NP;

-- [Phase 6 · block 11 · 📖 Prove Snowflake answered, under the MCP role]
SELECT start_time, user_name, role_name, LEFT(query_text, 100) AS query_text
FROM TABLE(BTL_LAKEHOUSE.INFORMATION_SCHEMA.QUERY_HISTORY(RESULT_LIMIT => 200))
WHERE role_name = 'BTL_MCP_ROLE' AND start_time > DATEADD(minute, -15, CURRENT_TIMESTAMP())
ORDER BY start_time DESC LIMIT 10;

-- ============================================================
-- Phase 7: Recap (43-45 min)
-- Source: .snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_7_recap.md
-- ============================================================

-- ============================================================
-- Phase 8: Cleanup (after the session)
-- Source: .snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_8_cleanup.md
-- ============================================================

-- [Phase 8 · block 1 · 📖 Why the order matters]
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
