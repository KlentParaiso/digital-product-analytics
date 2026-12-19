-- Grain: user_pseudo_id x activity_date (a user is active on a date if any event occurred). BigQuery-only (user-level).
CREATE OR REPLACE VIEW `{{PROJECT_ID}}.ga4_analytics.mdl_user_activity_daily` AS
SELECT
  user_pseudo_id,
  event_date AS activity_date,
  COUNT(*) AS events,
  COUNT(DISTINCT session_key) AS sessions
FROM `{{PROJECT_ID}}.ga4_analytics.events_clean`
GROUP BY user_pseudo_id, event_date;
