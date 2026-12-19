-- Grain: one row per session_key (user_pseudo_id + ga_session_id). Sessions without session_start are kept.
-- Cross-midnight sessions stay whole; session_date = date of the first event.
-- Stage flags record event presence only (unordered); ordered funnels are built from events_clean.
CREATE OR REPLACE TABLE `{{PROJECT_ID}}.ga4_analytics.sessions`
CLUSTER BY session_date, user_pseudo_id
AS
WITH s AS (
  SELECT
    session_key,
    ANY_VALUE(user_pseudo_id) AS user_pseudo_id,
    ANY_VALUE(ga_session_id) AS ga_session_id,
    MAX(ga_session_number) AS ga_session_number,
    MIN(event_date) AS session_date,
    MIN(event_ts) AS session_start_ts,
    MAX(event_ts) AS session_end_ts,
    COUNT(DISTINCT event_date) > 1 AS crosses_midnight,
    COUNTIF(event_name = 'session_start') AS session_start_events,
    COUNT(*) AS events,
    COUNTIF(event_name = 'page_view') AS page_views,
    IFNULL(MAX(session_engaged), 0) = 1 AS is_engaged,
    IFNULL(SUM(engagement_time_msec), 0) AS engagement_time_msec,
    LOGICAL_OR(event_name = 'view_item') AS has_view_item,
    LOGICAL_OR(event_name = 'add_to_cart') AS has_add_to_cart,
    LOGICAL_OR(event_name = 'begin_checkout') AS has_begin_checkout,
    LOGICAL_OR(event_name = 'add_shipping_info') AS has_add_shipping_info,
    LOGICAL_OR(event_name = 'add_payment_info') AS has_add_payment_info,
    LOGICAL_OR(event_name = 'purchase') AS has_purchase,
    COUNTIF(event_name = 'purchase') AS purchase_events,
    COUNT(DISTINCT transaction_id) AS valid_transaction_ids,
    ARRAY_AGG(STRUCT(device_category, device_os, country, page_location)
      ORDER BY event_timestamp, event_bundle_sequence_id LIMIT 1)[OFFSET(0)] AS first_event,
    ARRAY_AGG(IF(param_source != '(missing)', STRUCT(param_source AS source, param_medium AS medium, param_campaign AS campaign), NULL)
      IGNORE NULLS ORDER BY event_timestamp, event_bundle_sequence_id LIMIT 1)[SAFE_OFFSET(0)] AS traffic
  FROM `{{PROJECT_ID}}.ga4_analytics.events_clean`
  GROUP BY session_key
)
SELECT
  * EXCEPT (first_event, traffic),
  session_start_events > 0 AS has_session_start,
  TIMESTAMP_DIFF(session_end_ts, session_start_ts, SECOND) AS duration_sec,
  first_event.device_category,
  first_event.device_os,
  first_event.country,
  first_event.page_location AS landing_page_location,
  IFNULL(traffic.source, '(missing)') AS session_source,
  IFNULL(traffic.medium, '(missing)') AS session_medium,
  IFNULL(traffic.campaign, '(missing)') AS session_campaign,
  CASE
    WHEN traffic.source = '(direct)' OR traffic.medium = '(none)' THEN 'Direct'
    WHEN traffic.medium = 'organic' THEN 'Organic Search'
    WHEN traffic.medium IN ('cpc', 'ppc', 'paidsearch') THEN 'Paid Search'
    WHEN traffic.medium IN ('display', 'cpm', 'banner') THEN 'Display'
    WHEN traffic.medium = 'referral' THEN 'Referral'
    WHEN traffic.medium = 'email' THEN 'Email'
    WHEN traffic.medium = 'affiliate' THEN 'Affiliates'
    WHEN traffic.medium = '(other)' THEN 'Other (obfuscated)'
    WHEN traffic.medium IS NULL OR traffic.medium IN ('(missing)', '(not set)') THEN 'Unknown'
    ELSE 'Other'
  END AS session_channel
FROM s;
