-- Grain: session_date x device_category x session_channel. Sequential session counts (additive).
-- Step rate = SUM(step n) / SUM(step n-1) across any filter; never average row-level rates.
CREATE OR REPLACE VIEW `{{PROJECT_ID}}.ga4_analytics.rpt_funnel_daily` AS
SELECT
  session_date,
  device_category,
  session_channel,
  COUNTIF(reached_view_item) AS s1_view_item,
  COUNTIF(reached_add_to_cart) AS s2_add_to_cart,
  COUNTIF(reached_begin_checkout) AS s3_begin_checkout,
  COUNTIF(reached_add_shipping_info) AS s3a_add_shipping_info,
  COUNTIF(reached_add_payment_info) AS s3b_add_payment_info,
  COUNTIF(reached_purchase) AS s4_purchase,
  COUNTIF(reached_purchase_kpi) AS s4_purchase_kpi,
  COUNTIF(n_add_to_cart > 0) AS sessions_any_add_to_cart,
  COUNTIF(n_begin_checkout > 0) AS sessions_any_begin_checkout,
  COUNTIF(n_purchase > 0) AS sessions_any_purchase,
  COUNTIF(purchase_out_of_sequence) AS sessions_purchase_out_of_sequence,
  COUNTIF(has_timestamp_tie) AS sessions_with_timestamp_tie,
  IFNULL(SUM(sec_checkout_to_purchase), 0) AS sum_sec_checkout_to_purchase,
  IFNULL(SUM(sec_view_to_purchase), 0) AS sum_sec_view_to_purchase
FROM `{{PROJECT_ID}}.ga4_analytics.mdl_session_funnel`
GROUP BY 1, 2, 3;
