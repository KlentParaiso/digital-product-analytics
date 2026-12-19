-- Grain: one row per source event (all events kept). event_params/items read via scalar subqueries
-- (no row multiplication). Not date-partitioned: Sandbox partition expiry would drop 2020-21 partitions.
CREATE OR REPLACE TABLE `{{PROJECT_ID}}.ga4_analytics.events_clean`
CLUSTER BY event_date, event_name, user_pseudo_id
AS
WITH src AS (
  SELECT
    PARSE_DATE('%Y%m%d', event_date) AS event_date,
    event_timestamp,
    event_bundle_sequence_id,
    event_name,
    user_pseudo_id,
    user_first_touch_timestamp,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'ga_session_id') AS ga_session_id,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'ga_session_number') AS ga_session_number,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'page_location') AS page_location,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'entrances') AS entrances,
    (SELECT COALESCE(value.int_value, SAFE_CAST(value.string_value AS INT64))
       FROM UNNEST(event_params) WHERE key = 'session_engaged') AS session_engaged,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'engagement_time_msec') AS engagement_time_msec,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'source') AS p_source,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'medium') AS p_medium,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'campaign') AS p_campaign,
    traffic_source.source AS u_source,
    traffic_source.medium AS u_medium,
    traffic_source.name AS u_campaign,
    device.category AS device_category,
    device.operating_system AS device_os,
    geo.country AS country,
    IF(event_name = 'purchase', ecommerce.transaction_id, NULL) AS txn_raw,
    IF(event_name = 'purchase', ecommerce.purchase_revenue_in_usd, NULL) AS purchase_revenue_usd,
    IF(event_name = 'purchase', ecommerce.purchase_revenue IS DISTINCT FROM ecommerce.purchase_revenue_in_usd, NULL)
      AS revenue_local_mismatch,
    IF(event_name = 'purchase', EXISTS (
      SELECT 1 FROM UNNEST(event_params) WHERE key IN ('transaction_id', 'value', 'tax', 'payment_type')), NULL)
      AS has_purchase_params,
    ARRAY_LENGTH(items) AS item_rows,
    (SELECT SUM(i.quantity) FROM UNNEST(items) AS i) AS item_quantity,
    IF(event_name = 'purchase', (SELECT SUM(i.item_revenue_in_usd) FROM UNNEST(items) AS i), NULL) AS item_revenue_usd
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
)
SELECT
  event_date,
  TIMESTAMP_MICROS(event_timestamp) AS event_ts,
  event_timestamp,
  event_bundle_sequence_id,
  event_name,
  user_pseudo_id,
  ga_session_id,
  ga_session_number,
  CONCAT(user_pseudo_id, '.', CAST(ga_session_id AS STRING)) AS session_key,
  TIMESTAMP_MICROS(user_first_touch_timestamp) AS user_first_touch_ts,
  page_location,
  entrances,
  session_engaged,
  engagement_time_msec,
  -- Placeholder normalisation: NULL/'' -> '(missing)'; '(not set)'/'(data deleted)' -> '(not set)';
  -- '<Other>' (obfuscated bucket) -> '(other)'. '(direct)', '(none)', 'organic' etc. are kept as-is.
  CASE WHEN TRIM(IFNULL(p_source, '')) = '' THEN '(missing)' WHEN p_source IN ('(not set)', '(data deleted)') THEN '(not set)'
       WHEN p_source = '<Other>' THEN '(other)' ELSE p_source END AS param_source,
  CASE WHEN TRIM(IFNULL(p_medium, '')) = '' THEN '(missing)' WHEN p_medium IN ('(not set)', '(data deleted)') THEN '(not set)'
       WHEN p_medium = '<Other>' THEN '(other)' ELSE p_medium END AS param_medium,
  CASE WHEN TRIM(IFNULL(p_campaign, '')) = '' THEN '(missing)' WHEN p_campaign IN ('(not set)', '(data deleted)') THEN '(not set)'
       WHEN p_campaign = '<Other>' THEN '(other)' ELSE p_campaign END AS param_campaign,
  CASE WHEN TRIM(IFNULL(u_source, '')) = '' THEN '(missing)' WHEN u_source IN ('(not set)', '(data deleted)') THEN '(not set)'
       WHEN u_source = '<Other>' THEN '(other)' ELSE u_source END AS user_source,
  CASE WHEN TRIM(IFNULL(u_medium, '')) = '' THEN '(missing)' WHEN u_medium IN ('(not set)', '(data deleted)') THEN '(not set)'
       WHEN u_medium = '<Other>' THEN '(other)' ELSE u_medium END AS user_medium,
  CASE WHEN TRIM(IFNULL(u_campaign, '')) = '' THEN '(missing)' WHEN u_campaign IN ('(not set)', '(data deleted)') THEN '(not set)'
       WHEN u_campaign = '<Other>' THEN '(other)' ELSE u_campaign END AS user_campaign,
  CASE WHEN TRIM(IFNULL(device_category, '')) = '' THEN '(missing)' ELSE device_category END AS device_category,
  CASE WHEN TRIM(IFNULL(device_os, '')) = '' THEN '(missing)' WHEN device_os IN ('(not set)', '<Other>') THEN '(other)'
       ELSE device_os END AS device_os,
  CASE WHEN TRIM(IFNULL(country, '')) = '' THEN '(missing)' WHEN country = '(not set)' THEN '(not set)'
       WHEN country = '<Other>' THEN '(other)' ELSE country END AS country,
  -- Transactions: only non-placeholder IDs are valid.
  CASE WHEN event_name != 'purchase' THEN NULL
       WHEN txn_raw IS NULL THEN 'null'
       WHEN TRIM(txn_raw) = '' THEN 'empty'
       WHEN txn_raw IN ('(not set)', '<Other>') THEN 'placeholder'
       ELSE 'valid' END AS txn_id_status,
  IF(IFNULL(txn_raw, '') NOT IN ('', '(not set)', '<Other>'), txn_raw, NULL) AS transaction_id,
  purchase_revenue_usd,
  CASE WHEN event_name != 'purchase' THEN NULL WHEN purchase_revenue_usd IS NULL THEN 'missing'
       WHEN purchase_revenue_usd = 0 THEN 'zero' ELSE 'positive' END AS revenue_status,
  revenue_local_mismatch,
  has_purchase_params,
  item_rows,
  item_quantity,
  item_revenue_usd,
  IF(event_name = 'purchase', ABS(IFNULL(purchase_revenue_usd, 0) - IFNULL(item_revenue_usd, 0)) > 0.01, NULL)
    AS item_revenue_mismatch
FROM src;
