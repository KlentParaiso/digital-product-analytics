-- Grain: session_date x device_category x session_channel. All measures additive (no distinct users).
-- KPI transactions are pre-aggregated per session before the join (no fan-out).
CREATE OR REPLACE VIEW `{{PROJECT_ID}}.ga4_analytics.rpt_session_daily` AS
WITH tx AS (
  SELECT session_key, COUNT(*) AS kpi_transactions, SUM(revenue_usd) AS kpi_revenue_usd
  FROM `{{PROJECT_ID}}.ga4_analytics.transactions`
  WHERE is_kpi_eligible
  GROUP BY session_key
)
SELECT
  s.session_date,
  s.device_category,
  s.session_channel,
  COUNT(*) AS sessions,
  COUNTIF(s.is_engaged) AS engaged_sessions,
  COUNTIF(s.ga_session_number = 1) AS first_sessions,
  COUNTIF(NOT s.has_session_start) AS sessions_without_session_start,
  SUM(s.events) AS events,
  SUM(s.page_views) AS page_views,
  SUM(s.engagement_time_msec) AS engagement_time_msec,
  SUM(s.duration_sec) AS duration_sec,
  COUNTIF(s.has_purchase) AS sessions_with_purchase_event,
  SUM(s.purchase_events) AS purchase_events,
  COUNTIF(tx.kpi_transactions IS NOT NULL) AS sessions_with_kpi_transaction,
  IFNULL(SUM(tx.kpi_transactions), 0) AS kpi_transactions,
  IFNULL(SUM(tx.kpi_revenue_usd), 0) AS kpi_revenue_usd
FROM `{{PROJECT_ID}}.ga4_analytics.sessions` AS s
LEFT JOIN tx USING (session_key)
GROUP BY 1, 2, 3;
