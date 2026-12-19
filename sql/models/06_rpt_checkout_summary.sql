-- Grain: device_category plus an 'All' row. Contains non-additive rates and quantiles: do not sum across rows.
-- Checkout session = sequential begin_checkout reached. Completed = purchase event at/after checkout.
CREATE OR REPLACE VIEW `{{PROJECT_ID}}.ga4_analytics.rpt_checkout_summary` AS
WITH f AS (
  SELECT d AS device_category, reached_add_shipping_info, reached_add_payment_info, reached_purchase,
         reached_purchase_kpi, sec_checkout_to_purchase
  FROM `{{PROJECT_ID}}.ga4_analytics.mdl_session_funnel`,
    UNNEST([device_category, 'All']) AS d  -- each session counted once per device row and once in 'All'
  WHERE reached_begin_checkout
)
SELECT
  device_category,
  COUNT(*) AS checkout_sessions,
  COUNTIF(reached_add_shipping_info) AS shipping_sessions,
  COUNTIF(reached_add_payment_info) AS payment_sessions,
  COUNTIF(reached_purchase) AS completed_sessions,
  COUNT(*) - COUNTIF(reached_purchase) AS abandoned_sessions,
  COUNTIF(reached_purchase_kpi) AS completed_kpi_sessions,
  SAFE_DIVIDE(COUNTIF(reached_purchase), COUNT(*)) AS completion_rate,
  SAFE_DIVIDE(COUNT(*) - COUNTIF(reached_purchase), COUNT(*)) AS abandonment_rate,
  APPROX_QUANTILES(sec_checkout_to_purchase, 100 IGNORE NULLS)[SAFE_OFFSET(50)] AS median_sec_checkout_to_purchase,
  APPROX_QUANTILES(sec_checkout_to_purchase, 100 IGNORE NULLS)[SAFE_OFFSET(90)] AS p90_sec_checkout_to_purchase,
  AVG(sec_checkout_to_purchase) AS mean_sec_checkout_to_purchase
FROM f
GROUP BY device_category;
