-- Grain: segment (All + device of anchor session). User-level ordered 7-day journeys.
-- Anchor = user's FIRST view_item. Each later step = earliest occurrence at/after the previous step and
-- within 168 h of the anchor, in any session. Only anchors on/before 2021-01-24 are eligible (full 7 days observed).
-- Same-session = all four steps in the anchor session. No product matching between view and purchase.
WITH kpi AS (SELECT transaction_id FROM `{{PROJECT_ID}}.ga4_analytics.transactions` WHERE is_kpi_eligible),
e AS (
  SELECT ec.user_pseudo_id, ec.session_key, ec.event_name, ec.event_timestamp AS ts, ec.event_date,
         k.transaction_id IS NOT NULL AS is_kpi
  FROM `{{PROJECT_ID}}.ga4_analytics.events_clean` AS ec
  LEFT JOIN kpi AS k ON ec.transaction_id = k.transaction_id
  WHERE ec.event_name IN ('view_item', 'add_to_cart', 'begin_checkout', 'purchase')
),
u AS (
  SELECT user_pseudo_id, ARRAY_AGG(STRUCT(event_name, ts, session_key, event_date, is_kpi)) AS ev
  FROM e GROUP BY 1
),
j1 AS (
  SELECT user_pseudo_id, ev,
    (SELECT AS STRUCT ts, session_key, event_date FROM UNNEST(ev) WHERE event_name = 'view_item' ORDER BY ts LIMIT 1) AS v
  FROM u
),
j2 AS (
  SELECT *, v.ts + 7 * 86400 * 1000000 AS t_end,
    (SELECT AS STRUCT ts, session_key FROM UNNEST(ev)
      WHERE event_name = 'add_to_cart' AND ts >= v.ts AND ts <= v.ts + 7 * 86400 * 1000000 ORDER BY ts LIMIT 1) AS c
  FROM j1 WHERE v IS NOT NULL
),
j3 AS (
  SELECT *, (SELECT AS STRUCT ts, session_key FROM UNNEST(ev)
      WHERE event_name = 'begin_checkout' AND ts >= c.ts AND ts <= t_end ORDER BY ts LIMIT 1) AS k
  FROM j2
),
j4 AS (
  SELECT *,
    (SELECT AS STRUCT ts, session_key FROM UNNEST(ev)
      WHERE event_name = 'purchase' AND ts >= k.ts AND ts <= t_end ORDER BY ts LIMIT 1) AS p,
    (SELECT AS STRUCT ts, session_key FROM UNNEST(ev)
      WHERE event_name = 'purchase' AND is_kpi AND ts >= k.ts AND ts <= t_end ORDER BY ts LIMIT 1) AS pk,
    (SELECT COUNT(DISTINCT session_key) FROM UNNEST(ev) WHERE ts BETWEEN v.ts AND t_end) AS sessions_in_window
  FROM j3
),
x AS (
  SELECT j4.*, s.device_category, v.event_date <= DATE '2021-01-24' AS eligible
  FROM j4 JOIN `{{PROJECT_ID}}.ga4_analytics.sessions` AS s ON s.session_key = j4.v.session_key
)
SELECT seg,
  COUNT(*) AS anchored_users,
  COUNTIF(eligible) AS eligible_users,
  COUNTIF(eligible AND c IS NOT NULL) AS cart_7d,
  COUNTIF(eligible AND k IS NOT NULL) AS checkout_7d,
  COUNTIF(eligible AND p IS NOT NULL) AS purchase_7d,
  COUNTIF(eligible AND pk IS NOT NULL) AS purchase_kpi_7d,
  COUNTIF(eligible AND p IS NOT NULL AND c.session_key = v.session_key AND k.session_key = v.session_key
          AND p.session_key = v.session_key) AS purchase_same_session,
  COUNTIF(eligible AND p IS NOT NULL AND NOT (c.session_key = v.session_key AND k.session_key = v.session_key
          AND p.session_key = v.session_key)) AS purchase_cross_session,
  APPROX_QUANTILES(IF(eligible AND p IS NOT NULL, (p.ts - v.ts) / 3.6e9, NULL), 100 IGNORE NULLS)[SAFE_OFFSET(50)]
    AS median_hours_view_to_purchase,
  AVG(IF(eligible AND p IS NOT NULL, sessions_in_window, NULL)) AS avg_sessions_in_window_purchasers
FROM x, UNNEST(['All', device_category]) AS seg
GROUP BY seg
ORDER BY anchored_users DESC;
