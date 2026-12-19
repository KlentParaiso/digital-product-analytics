-- Grain: one row per valid transaction_id. Canonical record = earliest purchase event
-- (tie-break: bundle sequence, user_pseudo_id, revenue). Invalid-ID purchases stay in events_clean only.
CREATE OR REPLACE TABLE `{{PROJECT_ID}}.ga4_analytics.transactions`
CLUSTER BY transaction_date
AS
WITH agg AS (
  SELECT
    transaction_id,
    COUNT(*) AS purchase_events,
    COUNT(DISTINCT user_pseudo_id) AS user_ids,
    COUNTIF(purchase_revenue_usd IS NULL) AS null_revenue_events,
    MAX(purchase_revenue_usd) - MIN(purchase_revenue_usd) AS revenue_range_usd,
    ARRAY_AGG(STRUCT(user_pseudo_id, session_key, event_ts, event_date, purchase_revenue_usd, revenue_status,
                     revenue_local_mismatch, has_purchase_params, item_rows, item_quantity, item_revenue_usd,
                     item_revenue_mismatch)
      ORDER BY event_timestamp, event_bundle_sequence_id, user_pseudo_id, purchase_revenue_usd LIMIT 1)[OFFSET(0)] AS c
  FROM `{{PROJECT_ID}}.ga4_analytics.events_clean`
  WHERE event_name = 'purchase' AND txn_id_status = 'valid'
  GROUP BY transaction_id
)
SELECT
  transaction_id,
  c.user_pseudo_id,
  c.session_key,
  c.event_ts AS transaction_ts,
  c.event_date AS transaction_date,
  c.purchase_revenue_usd AS revenue_usd,
  c.revenue_status,
  c.revenue_local_mismatch,
  c.has_purchase_params,
  c.item_rows,
  c.item_quantity,
  c.item_revenue_usd,
  c.item_revenue_mismatch,
  purchase_events,
  purchase_events - 1 AS duplicate_events,
  user_ids > 1 AS is_cross_user_collision,
  IFNULL(revenue_range_usd, 0) > 0.01 OR null_revenue_events NOT IN (0, purchase_events) AS is_revenue_conflict,
  NOT (user_ids > 1 OR IFNULL(revenue_range_usd, 0) > 0.01 OR null_revenue_events NOT IN (0, purchase_events))
    AS is_kpi_eligible
FROM agg;
