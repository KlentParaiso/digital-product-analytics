-- Grain: one summary row. KPI-eligible transactions only. Repeat within 30 days requires the first purchase
-- on/before 2021-01-01 (full 30 days observed). Repeats within 24 h may be split orders.
WITH t AS (
  SELECT user_pseudo_id, transaction_ts, transaction_date, revenue_usd,
         ROW_NUMBER() OVER (PARTITION BY user_pseudo_id ORDER BY transaction_ts, transaction_id) AS rn
  FROM `{{PROJECT_ID}}.ga4_analytics.transactions` WHERE is_kpi_eligible
),
u AS (
  SELECT user_pseudo_id, COUNT(*) AS n_tx, MIN(transaction_date) AS first_date,
         MIN(IF(rn = 1, transaction_ts, NULL)) AS t1, MIN(IF(rn = 2, transaction_ts, NULL)) AS t2,
         SUM(revenue_usd) AS revenue
  FROM t GROUP BY 1
)
SELECT
  COUNT(*) AS purchasers,
  SUM(n_tx) AS kpi_transactions,
  COUNTIF(n_tx = 1) AS purchasers_1_tx,
  COUNTIF(n_tx = 2) AS purchasers_2_tx,
  COUNTIF(n_tx >= 3) AS purchasers_3plus_tx,
  SUM(IF(n_tx >= 2, revenue, 0)) AS repeat_purchaser_revenue_usd,
  SUM(revenue) AS revenue_usd,
  COUNTIF(n_tx >= 2 AND TIMESTAMP_DIFF(t2, t1, HOUR) < 24) AS second_tx_within_24h,
  COUNTIF(first_date <= DATE '2021-01-01') AS eligible_30d,
  COUNTIF(first_date <= DATE '2021-01-01' AND t2 <= TIMESTAMP_ADD(t1, INTERVAL 30 DAY)) AS repeat_within_30d,
  APPROX_QUANTILES(TIMESTAMP_DIFF(t2, t1, HOUR), 100 IGNORE NULLS)[SAFE_OFFSET(50)] AS median_hours_to_2nd_tx
FROM u;
