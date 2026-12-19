-- Grain: period ('All' and each month). Holds distinct counts and rates that cannot be summed from daily views.
-- Each source row is assigned to 'All' and to its month, so distinct counts are exact per period.
CREATE OR REPLACE VIEW `{{PROJECT_ID}}.ga4_analytics.rpt_kpi_summary` AS
WITH ev AS (
  SELECT p AS period, COUNT(*) AS events, COUNT(DISTINCT user_pseudo_id) AS users,
         COUNTIF(event_name = 'purchase') AS purchase_events
  FROM `{{PROJECT_ID}}.ga4_analytics.events_clean`, UNNEST(['All', FORMAT_DATE('%Y-%m', event_date)]) AS p
  GROUP BY p
),
tx_session AS (
  SELECT DISTINCT session_key, TRUE AS has_tx FROM `{{PROJECT_ID}}.ga4_analytics.transactions` WHERE is_kpi_eligible
),
se AS (
  SELECT p AS period, COUNT(*) AS sessions, COUNTIF(s.is_engaged) AS engaged_sessions,
         COUNTIF(s.has_purchase) AS sessions_with_purchase_event,
         COUNTIF(x.has_tx) AS sessions_with_kpi_transaction
  FROM `{{PROJECT_ID}}.ga4_analytics.sessions` AS s
  LEFT JOIN tx_session AS x USING (session_key),
  UNNEST(['All', FORMAT_DATE('%Y-%m', s.session_date)]) AS p
  GROUP BY p
),
tr AS (
  SELECT p AS period, COUNT(*) AS kpi_transactions, SUM(revenue_usd) AS kpi_revenue_usd,
         COUNT(DISTINCT user_pseudo_id) AS purchasers
  FROM `{{PROJECT_ID}}.ga4_analytics.transactions`, UNNEST(['All', FORMAT_DATE('%Y-%m', transaction_date)]) AS p
  WHERE is_kpi_eligible
  GROUP BY p
)
SELECT
  period,
  ev.events,
  ev.users,
  se.sessions,
  se.engaged_sessions,
  ev.purchase_events,
  se.sessions_with_purchase_event,
  se.sessions_with_kpi_transaction,
  tr.kpi_transactions,
  tr.kpi_revenue_usd,
  tr.purchasers,
  SAFE_DIVIDE(tr.kpi_revenue_usd, tr.kpi_transactions) AS aov_usd,
  SAFE_DIVIDE(se.engaged_sessions, se.sessions) AS engaged_session_rate,
  SAFE_DIVIDE(se.sessions_with_kpi_transaction, se.sessions) AS session_conversion_rate,
  SAFE_DIVIDE(tr.purchasers, ev.users) AS user_conversion_rate
FROM ev
JOIN se USING (period)
JOIN tr USING (period);
