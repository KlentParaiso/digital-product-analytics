-- Grain: one row per user_pseudo_id. Cohorts only from an OBSERVED first_visit; users without one get no
-- cohort (not assumed returning). traffic_source = first-user acquisition, not session attribution.
-- Observation window ends 2021-01-31: retention day-N is complete only if days_observable >= N.
CREATE OR REPLACE TABLE `{{PROJECT_ID}}.ga4_analytics.users`
CLUSTER BY user_pseudo_id
AS
WITH ev AS (
  SELECT
    user_pseudo_id,
    MIN(event_ts) AS first_seen_ts,
    MAX(event_ts) AS last_seen_ts,
    MIN(event_date) AS first_seen_date,
    MAX(event_date) AS last_seen_date,
    MIN(IF(event_name = 'first_visit', event_ts, NULL)) AS first_visit_ts,
    MIN(IF(event_name = 'first_visit', event_date, NULL)) AS first_visit_date,
    COUNTIF(event_name = 'first_visit') AS first_visit_events,
    MIN(user_first_touch_ts) AS user_first_touch_ts,
    COUNT(DISTINCT session_key) AS sessions,
    COUNT(DISTINCT event_date) AS active_days,
    COUNTIF(event_name = 'purchase') AS purchase_events,
    COUNT(DISTINCT FORMAT('%s|%s|%s', user_source, user_medium, user_campaign)) AS acquisition_variants,
    ARRAY_AGG(STRUCT(user_source, user_medium, user_campaign, device_category, country)
      ORDER BY event_timestamp, event_bundle_sequence_id LIMIT 1)[OFFSET(0)] AS f
  FROM `{{PROJECT_ID}}.ga4_analytics.events_clean`
  GROUP BY user_pseudo_id
),
tx AS (
  SELECT
    user_pseudo_id,
    COUNT(*) AS kpi_transactions,
    SUM(revenue_usd) AS kpi_revenue_usd,
    MIN(transaction_ts) AS first_transaction_ts
  FROM `{{PROJECT_ID}}.ga4_analytics.transactions`
  WHERE is_kpi_eligible
  GROUP BY user_pseudo_id
)
SELECT
  ev.* EXCEPT (f),
  f.user_source AS acquisition_source,
  f.user_medium AS acquisition_medium,
  f.user_campaign AS acquisition_campaign,
  CASE
    WHEN f.user_source = '(direct)' OR f.user_medium = '(none)' THEN 'Direct'
    WHEN f.user_medium = 'organic' THEN 'Organic Search'
    WHEN f.user_medium IN ('cpc', 'ppc', 'paidsearch') THEN 'Paid Search'
    WHEN f.user_medium IN ('display', 'cpm', 'banner') THEN 'Display'
    WHEN f.user_medium = 'referral' THEN 'Referral'
    WHEN f.user_medium = 'email' THEN 'Email'
    WHEN f.user_medium = 'affiliate' THEN 'Affiliates'
    WHEN f.user_medium = '(other)' THEN 'Other (obfuscated)'
    WHEN f.user_medium IN ('(missing)', '(not set)') THEN 'Unknown'
    ELSE 'Other'
  END AS acquisition_channel,
  f.device_category AS first_device_category,
  f.country AS first_country,
  first_visit_ts IS NOT NULL AS has_first_visit,
  CASE WHEN first_visit_ts IS NULL THEN 'no_first_visit_observed'
       WHEN first_visit_events > 1 THEN 'multiple_first_visit'
       WHEN first_seen_ts < first_visit_ts THEN 'events_before_first_visit'
       ELSE 'observed' END AS cohort_status,
  DATE_TRUNC(first_visit_date, WEEK(MONDAY)) AS cohort_week,
  DATE_TRUNC(first_visit_date, MONTH) AS cohort_month,
  DATE_DIFF(DATE '2021-01-31', first_visit_date, DAY) AS days_observable,
  DATE_DIFF(DATE '2021-01-31', first_visit_date, DAY) >= 7 AS d7_window_complete,
  DATE_DIFF(DATE '2021-01-31', first_visit_date, DAY) >= 30 AS d30_window_complete,
  IFNULL(tx.kpi_transactions, 0) AS kpi_transactions,
  IFNULL(tx.kpi_revenue_usd, 0) AS kpi_revenue_usd,
  tx.first_transaction_ts
FROM ev
LEFT JOIN tx USING (user_pseudo_id);
