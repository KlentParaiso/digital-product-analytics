-- Grain: transaction_date x device_category x session_channel x acquisition_channel (valid transactions).
-- Joins are 1:1 (session_key, user_pseudo_id unique), so revenue/counts are not multiplied.
-- Purchasing users are non-additive across rows: use rpt_kpi_summary.
CREATE OR REPLACE VIEW `{{PROJECT_ID}}.ga4_analytics.rpt_revenue_daily` AS
SELECT
  t.transaction_date,
  s.device_category,
  s.session_channel,
  u.acquisition_channel,
  COUNTIF(t.is_kpi_eligible) AS kpi_transactions,
  SUM(IF(t.is_kpi_eligible, t.revenue_usd, 0)) AS kpi_revenue_usd,
  SUM(IF(t.is_kpi_eligible, t.item_quantity, 0)) AS kpi_item_quantity,
  COUNTIF(t.is_kpi_eligible AND t.item_revenue_mismatch) AS kpi_item_revenue_mismatch,
  COUNTIF(NOT t.is_kpi_eligible) AS excluded_transactions,
  SUM(IF(NOT t.is_kpi_eligible, t.revenue_usd, 0)) AS excluded_revenue_usd
FROM `{{PROJECT_ID}}.ga4_analytics.transactions` AS t
LEFT JOIN `{{PROJECT_ID}}.ga4_analytics.sessions` AS s USING (session_key)
LEFT JOIN `{{PROJECT_ID}}.ga4_analytics.users` AS u ON u.user_pseudo_id = t.user_pseudo_id
GROUP BY 1, 2, 3, 4;
