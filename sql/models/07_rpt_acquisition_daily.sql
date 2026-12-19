-- First-user acquisition (traffic_source), separate from session attribution.
-- Grain: first_seen_date x acquisition_channel x acquisition_medium x first_device_category.
-- Each user falls in exactly one row, so users/purchasers are additive here.
-- first_seen_date = first observed event in the window (not a true acquisition date for users without first_visit).
CREATE OR REPLACE VIEW `{{PROJECT_ID}}.ga4_analytics.rpt_acquisition_daily` AS
SELECT
  first_seen_date,
  acquisition_channel,
  acquisition_medium,
  first_device_category,
  COUNT(*) AS users,
  COUNTIF(has_first_visit) AS users_with_first_visit,
  COUNTIF(NOT has_first_visit) AS users_without_first_visit,
  SUM(sessions) AS sessions,
  COUNTIF(kpi_transactions > 0) AS purchasers,
  SUM(kpi_transactions) AS kpi_transactions,
  SUM(kpi_revenue_usd) AS kpi_revenue_usd
FROM `{{PROJECT_ID}}.ga4_analytics.users`
GROUP BY 1, 2, 3, 4;
