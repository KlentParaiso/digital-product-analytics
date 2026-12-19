-- Grain: segment (All + device). Session-level checkout completion, two definitions:
--   strict = sequential view -> cart -> checkout reached (mdl_session_funnel), completed = purchase at/after that checkout
--   all    = any begin_checkout in session, completed = purchase at/after the FIRST begin_checkout
-- KPI transactions are counted (not sessions) only if their canonical timestamp is at/after the checkout.
WITH kpi AS (
  SELECT transaction_id, session_key, UNIX_MICROS(transaction_ts) AS tx_ts
  FROM `{{PROJECT_ID}}.ga4_analytics.transactions` WHERE is_kpi_eligible
),
ev AS (
  SELECT e.session_key, e.event_name, e.event_timestamp AS ts, k.transaction_id IS NOT NULL AS is_kpi
  FROM `{{PROJECT_ID}}.ga4_analytics.events_clean` AS e
  LEFT JOIN kpi AS k ON e.transaction_id = k.transaction_id
  WHERE e.event_name IN ('begin_checkout', 'purchase')
),
a AS (
  SELECT session_key, MIN(IF(event_name = 'begin_checkout', ts, NULL)) AS t_checkout
  FROM ev GROUP BY 1 HAVING t_checkout IS NOT NULL
),
ac AS (
  SELECT a.session_key, a.t_checkout,
         LOGICAL_OR(ev.event_name = 'purchase' AND ev.ts >= a.t_checkout) AS completed_any,
         LOGICAL_OR(ev.event_name = 'purchase' AND ev.ts >= a.t_checkout AND ev.is_kpi) AS completed_kpi
  FROM a JOIN ev USING (session_key) GROUP BY 1, 2
),
tx_all AS (
  SELECT ac.session_key, COUNT(*) AS n FROM ac JOIN kpi USING (session_key) WHERE kpi.tx_ts >= ac.t_checkout GROUP BY 1
),
st AS (
  SELECT session_key, reached_add_shipping_info, reached_add_payment_info, reached_purchase, reached_purchase_kpi,
         UNIX_MICROS(ts_begin_checkout) AS t_strict
  FROM `{{PROJECT_ID}}.ga4_analytics.mdl_session_funnel` WHERE reached_begin_checkout
),
tx_strict AS (
  SELECT st.session_key, COUNT(*) AS n FROM st JOIN kpi USING (session_key) WHERE kpi.tx_ts >= st.t_strict GROUP BY 1
),
p AS (
  SELECT ac.*, s.device_category,
         st.session_key IS NOT NULL AS strict_checkout,
         IFNULL(st.reached_add_shipping_info, FALSE) AS strict_shipping,
         IFNULL(st.reached_add_payment_info, FALSE) AS strict_payment,
         IFNULL(st.reached_purchase, FALSE) AS strict_completed,
         IFNULL(st.reached_purchase_kpi, FALSE) AS strict_completed_kpi,
         IFNULL(ta.n, 0) AS tx_after_any_checkout,
         IFNULL(ts.n, 0) AS tx_after_strict_checkout
  FROM ac
  JOIN `{{PROJECT_ID}}.ga4_analytics.sessions` AS s USING (session_key)
  LEFT JOIN st USING (session_key)
  LEFT JOIN tx_all AS ta USING (session_key)
  LEFT JOIN tx_strict AS ts USING (session_key)
)
SELECT seg,
  COUNT(*) AS all_checkout_sessions,
  COUNTIF(completed_any) AS all_completed_sessions,
  COUNTIF(completed_kpi) AS all_completed_kpi_sessions,
  SUM(tx_after_any_checkout) AS kpi_tx_after_any_checkout,
  COUNTIF(strict_checkout) AS strict_checkout_sessions,
  COUNTIF(strict_shipping) AS strict_shipping_sessions,
  COUNTIF(strict_payment) AS strict_payment_sessions,
  COUNTIF(strict_completed) AS strict_completed_sessions,
  COUNTIF(strict_completed_kpi) AS strict_completed_kpi_sessions,
  SUM(tx_after_strict_checkout) AS kpi_tx_after_strict_checkout
FROM p, UNNEST(['All', device_category]) AS seg
GROUP BY seg
ORDER BY all_checkout_sessions DESC;
