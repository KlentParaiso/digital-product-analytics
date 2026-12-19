-- Top session sources inside the Referral channel (checks for payment/self-referral inflation).
WITH tx AS (
  SELECT session_key, COUNT(*) AS kpi_transactions, SUM(revenue_usd) AS kpi_revenue_usd
  FROM `{{PROJECT_ID}}.ga4_analytics.transactions` WHERE is_kpi_eligible GROUP BY 1
)
SELECT s.session_source, COUNT(*) AS sessions, COUNTIF(tx.kpi_transactions IS NOT NULL) AS converting_sessions,
       IFNULL(SUM(tx.kpi_revenue_usd), 0) AS kpi_revenue_usd
FROM `{{PROJECT_ID}}.ga4_analytics.sessions` AS s
LEFT JOIN tx USING (session_key)
WHERE s.session_channel = 'Referral'
GROUP BY 1
ORDER BY sessions DESC
LIMIT 10;
