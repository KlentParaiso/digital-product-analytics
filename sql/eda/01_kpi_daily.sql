-- Grain: date. active_users = distinct users active that day (not additive across days).
WITH s AS (
  SELECT session_date AS date, SUM(sessions) AS sessions, SUM(engaged_sessions) AS engaged_sessions,
         SUM(sessions_with_purchase_event) AS purchase_event_sessions,
         SUM(sessions_with_kpi_transaction) AS converting_sessions
  FROM `{{PROJECT_ID}}.ga4_analytics.rpt_session_daily` GROUP BY 1
),
r AS (
  SELECT transaction_date AS date, SUM(kpi_transactions) AS kpi_transactions, SUM(kpi_revenue_usd) AS kpi_revenue_usd
  FROM `{{PROJECT_ID}}.ga4_analytics.rpt_revenue_daily` GROUP BY 1
),
u AS (SELECT activity_date AS date, COUNT(*) AS active_users FROM `{{PROJECT_ID}}.ga4_analytics.mdl_user_activity_daily` GROUP BY 1),
n AS (SELECT first_visit_date AS date, COUNT(*) AS new_users FROM `{{PROJECT_ID}}.ga4_analytics.users` WHERE has_first_visit GROUP BY 1)
SELECT d.date, d.month, d.weekday, d.is_weekend, u.active_users, IFNULL(n.new_users, 0) AS new_users,
       s.* EXCEPT (date), IFNULL(r.kpi_transactions, 0) AS kpi_transactions, IFNULL(r.kpi_revenue_usd, 0) AS kpi_revenue_usd
FROM `{{PROJECT_ID}}.ga4_analytics.dim_date` AS d
LEFT JOIN s USING (date) LEFT JOIN r USING (date) LEFT JOIN u USING (date) LEFT JOIN n USING (date)
ORDER BY d.date;
