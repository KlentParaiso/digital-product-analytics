-- Transaction identifiers and revenue availability for purchase events (one row per metric).
-- items are aggregated with scalar subqueries: one row per purchase event, no fan-out.
-- Requires the ecommerce/items fields to be confirmed by 04_schema_fields.sql.
WITH p AS (
  SELECT
    user_pseudo_id,
    ecommerce.transaction_id AS transaction_id,
    ecommerce.purchase_revenue_in_usd AS revenue_usd,
    ecommerce.purchase_revenue AS revenue_local,
    ecommerce.total_item_quantity AS total_item_quantity,
    event_value_in_usd,
    ARRAY_LENGTH(items) AS item_rows,
    (SELECT SUM(i.item_revenue_in_usd) FROM UNNEST(items) AS i) AS items_revenue_usd,
    (SELECT SUM(i.quantity) FROM UNNEST(items) AS i) AS items_quantity,
    (SELECT COUNTIF(IFNULL(i.item_name, '') IN ('', '<Other>', '(not set)')) FROM UNNEST(items) AS i) AS placeholder_item_names
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
    AND event_name = 'purchase'
),
f AS (
  SELECT *, IFNULL(transaction_id, '') NOT IN ('', '(not set)', '<Other>') AS valid_txn FROM p
),
purchase_level AS (
  SELECT
    CAST(COUNT(*) AS NUMERIC) AS purchase_events,
    CAST(COUNT(DISTINCT user_pseudo_id) AS NUMERIC) AS purchasing_user_pseudo_ids,
    CAST(COUNTIF(transaction_id IS NULL) AS NUMERIC) AS txn_id_null,
    CAST(COUNTIF(transaction_id = '') AS NUMERIC) AS txn_id_empty,
    CAST(COUNTIF(transaction_id IN ('(not set)', '<Other>')) AS NUMERIC) AS txn_id_placeholder,
    CAST(COUNTIF(valid_txn) AS NUMERIC) AS events_with_valid_txn_id,
    CAST(COUNTIF(revenue_usd IS NULL) AS NUMERIC) AS revenue_usd_null,
    CAST(COUNTIF(revenue_usd = 0) AS NUMERIC) AS revenue_usd_zero,
    CAST(COUNTIF(revenue_usd < 0) AS NUMERIC) AS revenue_usd_negative,
    CAST(COUNTIF(revenue_local IS DISTINCT FROM revenue_usd) AS NUMERIC) AS revenue_local_differs_from_usd,
    CAST(COUNTIF(event_value_in_usd IS NOT NULL) AS NUMERIC) AS event_value_in_usd_populated,
    CAST(COUNTIF(IFNULL(item_rows, 0) = 0) AS NUMERIC) AS purchases_without_items,
    CAST(COUNTIF(ABS(revenue_usd - items_revenue_usd) > 0.01) AS NUMERIC) AS revenue_vs_item_revenue_mismatch,
    CAST(COUNTIF(total_item_quantity IS DISTINCT FROM items_quantity) AS NUMERIC) AS quantity_vs_item_quantity_mismatch,
    CAST(SUM(item_rows) AS NUMERIC) AS purchase_item_rows,
    CAST(SUM(placeholder_item_names) AS NUMERIC) AS purchase_item_rows_placeholder_name,
    CAST(ROUND(SUM(revenue_usd), 2) AS NUMERIC) AS revenue_usd_all_purchase_events,
    CAST(ROUND(SUM(IF(valid_txn, revenue_usd, 0)), 2) AS NUMERIC) AS revenue_usd_valid_txn_events,
    CAST(ROUND(SUM(items_revenue_usd), 2) AS NUMERIC) AS item_revenue_usd_all_purchase_events
  FROM f
),
txn AS (
  SELECT
    transaction_id,
    COUNT(*) AS n_events,
    COUNT(DISTINCT user_pseudo_id) AS n_users,
    COUNT(DISTINCT revenue_usd) AS n_revenue_values,
    MAX(revenue_usd) AS revenue_usd
  FROM f WHERE valid_txn
  GROUP BY transaction_id
),
txn_level AS (
  SELECT
    CAST(COUNT(*) AS NUMERIC) AS distinct_valid_txn_ids,
    CAST(COUNTIF(n_events > 1) AS NUMERIC) AS txn_ids_on_multiple_events,
    CAST(IFNULL(SUM(n_events - 1), 0) AS NUMERIC) AS extra_events_for_repeated_txn_ids,
    CAST(COUNTIF(n_users > 1) AS NUMERIC) AS txn_ids_multiple_users,
    CAST(COUNTIF(n_revenue_values > 1) AS NUMERIC) AS txn_ids_conflicting_revenue,
    CAST(ROUND(SUM(revenue_usd), 2) AS NUMERIC) AS revenue_usd_dedup_by_txn_id
  FROM txn
)
SELECT metric, value
FROM (SELECT * FROM purchase_level CROSS JOIN txn_level)
UNPIVOT (value FOR metric IN (
  purchase_events, purchasing_user_pseudo_ids, txn_id_null, txn_id_empty, txn_id_placeholder,
  events_with_valid_txn_id, distinct_valid_txn_ids, txn_ids_on_multiple_events,
  extra_events_for_repeated_txn_ids, txn_ids_multiple_users, txn_ids_conflicting_revenue,
  revenue_usd_null, revenue_usd_zero, revenue_usd_negative, revenue_local_differs_from_usd,
  event_value_in_usd_populated, purchases_without_items, revenue_vs_item_revenue_mismatch,
  quantity_vs_item_quantity_mismatch, purchase_item_rows, purchase_item_rows_placeholder_name,
  revenue_usd_all_purchase_events, revenue_usd_valid_txn_events, revenue_usd_dedup_by_txn_id,
  item_revenue_usd_all_purchase_events
));
