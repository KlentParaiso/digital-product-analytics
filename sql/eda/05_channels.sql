-- Two separate perspectives (never combined): first-user acquisition (users) vs session attribution (sessions).
SELECT 'first_user_acquisition' AS perspective, acquisition_channel AS channel,
       SUM(users) AS users, SUM(users_with_first_visit) AS users_with_first_visit, SUM(purchasers) AS purchasers,
       SUM(sessions) AS sessions, CAST(NULL AS INT64) AS converting_sessions,
       SUM(kpi_transactions) AS kpi_transactions, SUM(kpi_revenue_usd) AS kpi_revenue_usd
FROM `{{PROJECT_ID}}.ga4_analytics.rpt_acquisition_daily`
GROUP BY 1, 2
UNION ALL
SELECT 'session_attribution', session_channel, NULL, NULL, NULL,
       SUM(sessions), SUM(sessions_with_kpi_transaction), SUM(kpi_transactions), SUM(kpi_revenue_usd)
FROM `{{PROJECT_ID}}.ga4_analytics.rpt_session_daily`
GROUP BY 1, 2
ORDER BY 1, 3 DESC, 6 DESC;
