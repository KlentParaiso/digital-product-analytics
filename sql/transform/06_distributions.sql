-- Category distributions in one query: 450-anomaly overlap (purchase events), transaction KPI status,
-- cohort status, acquisition vs session channels and raw medium values behind them.
SELECT 'purchase_anomaly_overlap' AS section,
  FORMAT('zero_revenue=%t | local_revenue_mismatch=%t | no_purchase_params=%t | txn_id=%s',
         revenue_status = 'zero', revenue_local_mismatch, NOT has_purchase_params, txn_id_status) AS category,
  COUNT(*) AS records,
  CAST(ROUND(SUM(purchase_revenue_usd), 2) AS NUMERIC) AS revenue_usd
FROM `{{PROJECT_ID}}.ga4_analytics.events_clean`
WHERE event_name = 'purchase'
GROUP BY 1, 2
UNION ALL
SELECT 'transaction_status',
  FORMAT('kpi_eligible=%t | collision=%t | conflict=%t | revenue=%s | item_mismatch=%t',
         is_kpi_eligible, is_cross_user_collision, is_revenue_conflict, revenue_status, item_revenue_mismatch),
  COUNT(*), CAST(ROUND(SUM(revenue_usd), 2) AS NUMERIC)
FROM `{{PROJECT_ID}}.ga4_analytics.transactions`
GROUP BY 1, 2
UNION ALL
SELECT 'cohort_status', cohort_status, COUNT(*), CAST(ROUND(SUM(kpi_revenue_usd), 2) AS NUMERIC)
FROM `{{PROJECT_ID}}.ga4_analytics.users`
GROUP BY 1, 2
UNION ALL
SELECT 'acquisition_channel (users)', acquisition_channel, COUNT(*), CAST(ROUND(SUM(kpi_revenue_usd), 2) AS NUMERIC)
FROM `{{PROJECT_ID}}.ga4_analytics.users`
GROUP BY 1, 2
UNION ALL
SELECT 'acquisition_medium (users)', acquisition_medium, COUNT(*), NULL
FROM `{{PROJECT_ID}}.ga4_analytics.users`
GROUP BY 1, 2
UNION ALL
SELECT 'session_channel (sessions)', session_channel, COUNT(*), NULL
FROM `{{PROJECT_ID}}.ga4_analytics.sessions`
GROUP BY 1, 2
UNION ALL
SELECT 'session_medium (sessions)', session_medium, COUNT(*), NULL
FROM `{{PROJECT_ID}}.ga4_analytics.sessions`
GROUP BY 1, 2
ORDER BY section, records DESC;
