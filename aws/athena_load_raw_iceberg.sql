-- ============================================================
-- Snowflake x AWS Better Together for Lakehouse
-- Athena: 5 CoffeeRUs CSVs -> Apache Iceberg tables in AWS Glue (coffeerus_raw)
--
-- Used two ways:
--   1. Automatically, by the CloudFormation pre-work stack (Lambda seed).
--   2. Manually (fallback): in the Athena query editor, workgroup btl-lakehouse,
--      replace <s3_bucket> with your bucket and run one statement at a time.
--
-- Expected CSV layout (the stack writes it for you):
--   s3://<s3_bucket>/raw/<file name without .csv>/<file name>.csv
--
-- Keep semicolons out of comments: the Lambda seed splits this file on them.
-- ============================================================

CREATE DATABASE IF NOT EXISTS coffeerus_staging;

CREATE DATABASE IF NOT EXISTS coffeerus_raw;

CREATE EXTERNAL TABLE IF NOT EXISTS coffeerus_staging.bean_sales_transactions_csv (
  entity_id string, transaction_id string, customer_id string, coffee_bean_id string,
  transaction_date string, units_sold string, gross_revenue string, net_revenue string,
  cost_of_good string, profit_margin string, sales_channel string, promotion_code string,
  coffee_bean_type string, coffee_bean_origin string, coffee_bean_roast_level string,
  season string, customer_age_group string)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
LOCATION 's3://<s3_bucket>/raw/bean_sales_transactions/'
TBLPROPERTIES ('skip.header.line.count'='1');

CREATE EXTERNAL TABLE IF NOT EXISTS coffeerus_staging.dim_coffee_catalog_csv (
  entity_id string, bean_id string, bean_variety string, bean_type_category string,
  source_country string, source_farm string, roast_intensity string, flavor_note string,
  processing_type string, fair_trade_certified string, price_tier string,
  harvest_season string, altitude_range string, caffeine_content string,
  cupping_score string, shelf_life_days string)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
LOCATION 's3://<s3_bucket>/raw/dim_coffee_catalog/'
TBLPROPERTIES ('skip.header.line.count'='1');

CREATE EXTERNAL TABLE IF NOT EXISTS coffeerus_staging.dim_customer_demographics_csv (
  entity_id string, customer_id string, age_group string, gender_category string,
  income_segment string, education_level string, location_state string,
  location_type string, household_size string, coffee_consumption_level string,
  customer_segment string, lifestyle_category string, registration_date string,
  preferred_contact_method string)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
LOCATION 's3://<s3_bucket>/raw/dim_customer_demographics/'
TBLPROPERTIES ('skip.header.line.count'='1');

CREATE EXTERNAL TABLE IF NOT EXISTS coffeerus_staging.dim_calendar_csv (
  entity_id string, date_key string, full_date string, day_of_week_name string,
  week_of_year string, month_number string, month_name string, quarter_number string,
  season_name string, year_number string, is_holiday_flag string,
  coffee_season_type string, holiday string, season string, seasonal string,
  is_weekend string, fiscal_quarter string, coffee_harvest_season string)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
LOCATION 's3://<s3_bucket>/raw/dim_calendar/'
TBLPROPERTIES ('skip.header.line.count'='1');

CREATE EXTERNAL TABLE IF NOT EXISTS coffeerus_staging.customer_engagement_metrics_csv (
  entity_id string, engagement_id string, customer_id string, bean_id string,
  engagement_date string, page_view string, time_spent_minute string, email_open string,
  click_through_rate string, repeat_purchase_indicator string,
  customer_satisfaction_score string, referral_count string, coffee_bean_type string,
  coffee_bean_origin string, engagement_channel string, season string)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
LOCATION 's3://<s3_bucket>/raw/customer_engagement_metrics/'
TBLPROPERTIES ('skip.header.line.count'='1');

CREATE TABLE coffeerus_raw.bean_sales_transactions
WITH (table_type = 'ICEBERG', format = 'PARQUET', is_external = false,
      location = 's3://<s3_bucket>/iceberg/raw/bean_sales_transactions/') AS
SELECT CAST(entity_id AS integer)            AS entity_id,
       transaction_id, customer_id, coffee_bean_id,
       CAST(transaction_date AS timestamp(6)) AS transaction_ts,
       CAST(units_sold AS integer)           AS units_sold,
       CAST(gross_revenue AS decimal(12,2))  AS gross_revenue,
       CAST(net_revenue AS decimal(12,2))    AS net_revenue,
       CAST(cost_of_good AS decimal(12,2))   AS cost_of_good,
       CAST(profit_margin AS decimal(12,2))  AS profit_margin,
       sales_channel, promotion_code, coffee_bean_type, coffee_bean_origin,
       coffee_bean_roast_level, season, customer_age_group
FROM coffeerus_staging.bean_sales_transactions_csv;

CREATE TABLE coffeerus_raw.coffee_catalog
WITH (table_type = 'ICEBERG', format = 'PARQUET', is_external = false,
      location = 's3://<s3_bucket>/iceberg/raw/coffee_catalog/') AS
SELECT CAST(entity_id AS integer) AS entity_id, bean_id, bean_variety, bean_type_category,
       source_country, source_farm, roast_intensity, flavor_note, processing_type,
       fair_trade_certified, price_tier, harvest_season, altitude_range,
       CAST(caffeine_content AS integer) AS caffeine_content,
       CAST(cupping_score AS integer)    AS cupping_score,
       CAST(shelf_life_days AS integer)  AS shelf_life_days
FROM coffeerus_staging.dim_coffee_catalog_csv;

CREATE TABLE coffeerus_raw.customer_demographics
WITH (table_type = 'ICEBERG', format = 'PARQUET', is_external = false,
      location = 's3://<s3_bucket>/iceberg/raw/customer_demographics/') AS
SELECT CAST(entity_id AS integer) AS entity_id, customer_id, age_group, gender_category,
       income_segment, education_level, location_state, location_type,
       household_size, coffee_consumption_level,
       customer_segment, lifestyle_category, CAST(registration_date AS date) AS registration_date,
       preferred_contact_method
FROM coffeerus_staging.dim_customer_demographics_csv;

CREATE TABLE coffeerus_raw.calendar
WITH (table_type = 'ICEBERG', format = 'PARQUET', is_external = false,
      location = 's3://<s3_bucket>/iceberg/raw/calendar/') AS
SELECT CAST(entity_id AS integer) AS entity_id, date_key, CAST(full_date AS date) AS full_date,
       day_of_week_name, CAST(week_of_year AS integer) AS week_of_year,
       CAST(month_number AS integer) AS month_number, month_name,
       CAST(quarter_number AS integer) AS quarter_number, season_name,
       CAST(year_number AS integer) AS year_number, is_holiday_flag, coffee_season_type,
       holiday, season, seasonal, is_weekend, fiscal_quarter, coffee_harvest_season
FROM coffeerus_staging.dim_calendar_csv;

CREATE TABLE coffeerus_raw.customer_engagement
WITH (table_type = 'ICEBERG', format = 'PARQUET', is_external = false,
      location = 's3://<s3_bucket>/iceberg/raw/customer_engagement/') AS
SELECT CAST(entity_id AS integer) AS entity_id, engagement_id, customer_id, bean_id,
       CAST(engagement_date AS date) AS engagement_date,
       CAST(page_view AS integer) AS page_view,
       CAST(time_spent_minute AS decimal(8,2)) AS time_spent_minute,
       CAST(email_open AS integer) AS email_open,
       CAST(click_through_rate AS decimal(8,2)) AS click_through_rate,
       CAST(repeat_purchase_indicator AS boolean) AS repeat_purchase_indicator,
       CAST(customer_satisfaction_score AS integer) AS customer_satisfaction_score,
       CAST(referral_count AS integer) AS referral_count,
       coffee_bean_type, coffee_bean_origin, engagement_channel, season
FROM coffeerus_staging.customer_engagement_metrics_csv;

SELECT 'bean_sales_transactions' AS t, count(*) AS n FROM coffeerus_raw.bean_sales_transactions UNION ALL
SELECT 'coffee_catalog',        count(*) FROM coffeerus_raw.coffee_catalog        UNION ALL
SELECT 'customer_demographics', count(*) FROM coffeerus_raw.customer_demographics UNION ALL
SELECT 'calendar',              count(*) FROM coffeerus_raw.calendar              UNION ALL
SELECT 'customer_engagement',   count(*) FROM coffeerus_raw.customer_engagement;
