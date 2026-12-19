-- Baseline profile. Results already verified by the author in BigQuery Sandbox
-- (recorded in reports/01_profiling_report.md); no need to re-run.
SELECT
  COUNT(*) AS total_events,
  COUNT(DISTINCT user_pseudo_id) AS distinct_user_pseudo_ids,
  COUNT(DISTINCT event_name) AS event_types,
  COUNT(DISTINCT event_date) AS days,
  MIN(PARSE_DATE('%Y%m%d', event_date)) AS first_date,
  MAX(PARSE_DATE('%Y%m%d', event_date)) AS last_date,
  COUNTIF(event_name = 'purchase') AS purchase_events,
  COUNT(DISTINCT IF(event_name = 'purchase', user_pseudo_id, NULL)) AS purchasing_user_pseudo_ids
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE _TABLE_SUFFIX BETWEEN '20201101' AND '20210131';
