-- Grain: dimension x segment (All, device, session_channel). Sequential same-session funnel counts (sessions).
WITH s AS (
  SELECT device_category, session_channel, SUM(sessions) AS sessions
  FROM `{{PROJECT_ID}}.ga4_analytics.rpt_session_daily` GROUP BY 1, 2
),
f AS (
  SELECT device_category, session_channel,
         SUM(s1_view_item) AS s1, SUM(s2_add_to_cart) AS s2, SUM(s3_begin_checkout) AS s3,
         SUM(s3a_add_shipping_info) AS s3a, SUM(s3b_add_payment_info) AS s3b,
         SUM(s4_purchase) AS s4, SUM(s4_purchase_kpi) AS s4k,
         SUM(sessions_any_purchase) AS any_purchase, SUM(sessions_purchase_out_of_sequence) AS out_of_seq
  FROM `{{PROJECT_ID}}.ga4_analytics.rpt_funnel_daily` GROUP BY 1, 2
),
j AS (SELECT * FROM s LEFT JOIN f USING (device_category, session_channel))
SELECT g.dim, g.seg, SUM(sessions) AS sessions,
       IFNULL(SUM(s1), 0) AS s1_view_item, IFNULL(SUM(s2), 0) AS s2_add_to_cart, IFNULL(SUM(s3), 0) AS s3_begin_checkout,
       IFNULL(SUM(s3a), 0) AS s3a_shipping, IFNULL(SUM(s3b), 0) AS s3b_payment,
       IFNULL(SUM(s4), 0) AS s4_purchase, IFNULL(SUM(s4k), 0) AS s4_purchase_kpi,
       IFNULL(SUM(any_purchase), 0) AS sessions_any_purchase, IFNULL(SUM(out_of_seq), 0) AS purchase_out_of_sequence
FROM j, UNNEST(ARRAY<STRUCT<dim STRING, seg STRING>>[('All', 'All'), ('device', device_category), ('session_channel', session_channel)]) AS g
GROUP BY 1, 2
ORDER BY 1, 3 DESC;
