-- Grain: one row per session with >=1 funnel event (BigQuery-only; session_key embeds user_pseudo_id).
-- Sequential rule: each step = EARLIEST occurrence at or after the previous step's timestamp, within the session.
--   view_item -> add_to_cart -> begin_checkout -> purchase; checkout sub-steps add_shipping_info -> add_payment_info.
-- Repeated events: only the first qualifying occurrence counts. Missing stage: progression stops (NULL).
-- Timestamp ties (equal event_timestamp) count as progression and are flagged. session_start is not required.
-- reached_purchase = behavioural purchase event (any ID); reached_purchase_kpi = event of a KPI-eligible transaction.
CREATE OR REPLACE VIEW `{{PROJECT_ID}}.ga4_analytics.mdl_session_funnel` AS
WITH kpi_txn AS (
  SELECT transaction_id FROM `{{PROJECT_ID}}.ga4_analytics.transactions` WHERE is_kpi_eligible
),
e AS (
  SELECT ec.session_key, ec.event_name, ec.event_timestamp AS ts, k.transaction_id IS NOT NULL AS is_kpi
  FROM `{{PROJECT_ID}}.ga4_analytics.events_clean` AS ec
  LEFT JOIN kpi_txn AS k ON ec.transaction_id = k.transaction_id  -- transaction_id unique in k: no fan-out
  WHERE ec.event_name IN ('view_item', 'add_to_cart', 'begin_checkout', 'add_shipping_info', 'add_payment_info', 'purchase')
),
s AS (
  SELECT
    session_key,
    COUNTIF(event_name = 'view_item') AS n_view_item,
    COUNTIF(event_name = 'add_to_cart') AS n_add_to_cart,
    COUNTIF(event_name = 'begin_checkout') AS n_begin_checkout,
    COUNTIF(event_name = 'purchase') AS n_purchase,
    ARRAY_AGG(STRUCT(event_name, ts, is_kpi)) AS ev
  FROM e
  GROUP BY session_key
),
s1 AS (SELECT *, (SELECT MIN(ts) FROM UNNEST(ev) WHERE event_name = 'view_item') AS t_view FROM s),
s2 AS (SELECT *, (SELECT MIN(ts) FROM UNNEST(ev) WHERE event_name = 'add_to_cart' AND ts >= t_view) AS t_cart FROM s1),
s3 AS (SELECT *, (SELECT MIN(ts) FROM UNNEST(ev) WHERE event_name = 'begin_checkout' AND ts >= t_cart) AS t_checkout FROM s2),
s4 AS (
  SELECT *,
    (SELECT MIN(ts) FROM UNNEST(ev) WHERE event_name = 'add_shipping_info' AND ts >= t_checkout) AS t_shipping,
    (SELECT MIN(ts) FROM UNNEST(ev) WHERE event_name = 'purchase' AND ts >= t_checkout) AS t_purchase,
    (SELECT MIN(ts) FROM UNNEST(ev) WHERE event_name = 'purchase' AND is_kpi AND ts >= t_checkout) AS t_purchase_kpi
  FROM s3
),
s5 AS (SELECT *, (SELECT MIN(ts) FROM UNNEST(ev) WHERE event_name = 'add_payment_info' AND ts >= t_shipping) AS t_payment FROM s4)
SELECT
  session_key,
  ss.session_date,
  ss.device_category,
  ss.session_channel,
  ss.has_session_start,
  f.n_view_item, f.n_add_to_cart, f.n_begin_checkout, f.n_purchase,
  t_view IS NOT NULL AS reached_view_item,
  t_cart IS NOT NULL AS reached_add_to_cart,
  t_checkout IS NOT NULL AS reached_begin_checkout,
  t_shipping IS NOT NULL AS reached_add_shipping_info,
  t_payment IS NOT NULL AS reached_add_payment_info,
  t_purchase IS NOT NULL AS reached_purchase,
  t_purchase_kpi IS NOT NULL AS reached_purchase_kpi,
  f.n_purchase > 0 AND t_purchase IS NULL AS purchase_out_of_sequence,
  IFNULL(t_cart = t_view OR t_checkout = t_cart OR t_purchase = t_checkout, FALSE) AS has_timestamp_tie,
  TIMESTAMP_MICROS(t_view) AS ts_view_item,
  TIMESTAMP_MICROS(t_checkout) AS ts_begin_checkout,
  TIMESTAMP_MICROS(t_purchase) AS ts_purchase,
  (t_purchase - t_checkout) / 1e6 AS sec_checkout_to_purchase,
  (t_purchase - t_view) / 1e6 AS sec_view_to_purchase
FROM s5 AS f
JOIN `{{PROJECT_ID}}.ga4_analytics.sessions` AS ss USING (session_key);  -- 1:1 on unique session_key
