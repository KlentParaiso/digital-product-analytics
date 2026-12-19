-- Reconciliation of cleaned layers against the Phase 1 baseline (expected = verified Phase 1 values).
WITH e AS (
  SELECT
    COUNT(*) AS events,
    COUNT(DISTINCT user_pseudo_id) AS users,
    COUNT(DISTINCT session_key) AS session_keys,
    COUNTIF(session_key IS NULL) AS null_session_keys,
    COUNTIF(event_name = 'purchase') AS purchase_events,
    COUNTIF(txn_id_status = 'valid') AS valid_txn_events,
    COUNTIF(txn_id_status IN ('null', 'empty', 'placeholder')) AS invalid_txn_events,
    CAST(ROUND(SUM(purchase_revenue_usd), 2) AS NUMERIC) AS revenue_all_purchase_events,
    CAST(ROUND(SUM(IF(txn_id_status = 'valid', purchase_revenue_usd, 0)), 2) AS NUMERIC) AS revenue_valid_txn_events
  FROM `{{PROJECT_ID}}.ga4_analytics.events_clean`
),
s AS (
  SELECT
    COUNT(*) AS sessions,
    COUNT(DISTINCT session_key) AS distinct_sessions,
    SUM(events) AS session_events,
    SUM(session_start_events) AS session_start_events,
    COUNTIF(NOT has_session_start) AS sessions_without_start,
    COUNTIF(crosses_midnight) AS cross_midnight_sessions,
    COUNTIF(is_engaged) AS engaged_sessions
  FROM `{{PROJECT_ID}}.ga4_analytics.sessions`
),
t AS (
  SELECT
    COUNT(*) AS transactions,
    COUNT(DISTINCT transaction_id) AS distinct_transactions,
    SUM(purchase_events) AS txn_purchase_events,
    SUM(duplicate_events) AS duplicate_events,
    COUNTIF(is_cross_user_collision) AS cross_user_collisions,
    COUNTIF(is_revenue_conflict) AS revenue_conflicts,
    COUNTIF(is_kpi_eligible) AS kpi_transactions,
    COUNTIF(is_kpi_eligible AND revenue_status = 'zero') AS kpi_zero_revenue,
    COUNTIF(is_kpi_eligible AND revenue_status = 'missing') AS kpi_missing_revenue,
    COUNTIF(is_kpi_eligible AND item_revenue_mismatch) AS kpi_item_revenue_mismatch,
    CAST(ROUND(SUM(revenue_usd), 2) AS NUMERIC) AS revenue_dedup_all,
    CAST(ROUND(SUM(IF(is_kpi_eligible, revenue_usd, 0)), 2) AS NUMERIC) AS revenue_kpi,
    CAST(ROUND(SUM(IF(NOT is_kpi_eligible, revenue_usd, 0)), 2) AS NUMERIC) AS revenue_excluded
  FROM `{{PROJECT_ID}}.ga4_analytics.transactions`
),
u AS (
  SELECT
    COUNT(*) AS users,
    COUNT(DISTINCT user_pseudo_id) AS distinct_users,
    SUM(sessions) AS user_sessions,
    SUM(purchase_events) AS user_purchase_events,
    SUM(kpi_transactions) AS user_kpi_transactions,
    COUNTIF(has_first_visit) AS users_with_first_visit,
    COUNTIF(NOT has_first_visit) AS users_without_first_visit,
    COUNTIF(cohort_status = 'multiple_first_visit') AS users_multiple_first_visit,
    COUNTIF(cohort_status = 'events_before_first_visit') AS users_events_before_first_visit,
    COUNTIF(acquisition_variants > 1) AS users_multiple_acquisition_values,
    COUNTIF(d7_window_complete) AS users_d7_complete,
    COUNTIF(d30_window_complete) AS users_d30_complete
  FROM `{{PROJECT_ID}}.ga4_analytics.users`
)
SELECT
  c.check_name,
  c.actual,
  c.expected,
  CASE WHEN c.expected IS NULL THEN 'info' WHEN c.actual = c.expected THEN 'pass' ELSE 'FAIL' END AS status
FROM e, s, t, u,
UNNEST(ARRAY<STRUCT<check_name STRING, actual NUMERIC, expected NUMERIC>>[
  ('events_clean rows = source events', e.events, 4295584),
  ('events_clean distinct users', e.users, 270154),
  ('events_clean distinct session keys', e.session_keys, 360129),
  ('events_clean null session keys', e.null_session_keys, 0),
  ('events_clean purchase events', e.purchase_events, 5692),
  ('purchase events with valid txn id', e.valid_txn_events, 4786),
  ('purchase events with invalid txn id', e.invalid_txn_events, 906),
  ('revenue USD: all purchase events', e.revenue_all_purchase_events, 362165),
  ('revenue USD: valid-txn purchase events', e.revenue_valid_txn_events, 330348),
  ('sessions rows', s.sessions, 360129),
  ('sessions rows = distinct keys', s.distinct_sessions, s.sessions),
  ('sessions: sum events = events_clean rows', s.session_events, e.events),
  ('sessions: sum session_start events', s.session_start_events, 354970),
  ('sessions without session_start', s.sessions_without_start, 5272),
  ('sessions crossing midnight', s.cross_midnight_sessions, 845),
  ('engaged sessions', s.engaged_sessions, NULL),
  ('transactions rows', t.transactions, 4451),
  ('transactions rows = distinct ids', t.distinct_transactions, t.transactions),
  ('transactions: sum purchase events = valid-txn events', t.txn_purchase_events, e.valid_txn_events),
  ('transactions: duplicate purchase events removed', t.duplicate_events, 335),
  ('purchase accounting: invalid + canonical + duplicates', e.invalid_txn_events + t.transactions + t.duplicate_events, e.purchase_events),
  ('transactions: cross-user collisions', t.cross_user_collisions, 15),
  ('transactions: revenue conflicts', t.revenue_conflicts, NULL),
  ('transactions: KPI-eligible', t.kpi_transactions, NULL),
  ('KPI transactions with zero revenue', t.kpi_zero_revenue, NULL),
  ('KPI transactions with missing revenue', t.kpi_missing_revenue, NULL),
  ('KPI transactions with item revenue mismatch', t.kpi_item_revenue_mismatch, NULL),
  ('revenue USD: deduplicated (canonical record)', t.revenue_dedup_all, NULL),
  ('revenue USD: KPI-eligible transactions', t.revenue_kpi, NULL),
  ('revenue USD: excluded transactions', t.revenue_excluded, NULL),
  ('revenue reconciliation: KPI + excluded = deduplicated', t.revenue_kpi + t.revenue_excluded, t.revenue_dedup_all),
  ('users rows', u.users, 270154),
  ('users rows = distinct ids', u.distinct_users, u.users),
  ('users: sum sessions = sessions rows', u.user_sessions, s.sessions),
  ('users: sum purchase events', u.user_purchase_events, 5692),
  ('users: sum KPI transactions', u.user_kpi_transactions, t.kpi_transactions),
  ('users with first_visit', u.users_with_first_visit, 257314),
  ('users without first_visit (no cohort)', u.users_without_first_visit, 12840),
  ('users with multiple first_visit', u.users_multiple_first_visit, NULL),
  ('users with events before first_visit', u.users_events_before_first_visit, NULL),
  ('users with >1 acquisition value', u.users_multiple_acquisition_values, NULL),
  ('cohort users with complete D7 window', u.users_d7_complete, NULL),
  ('cohort users with complete D30 window', u.users_d30_complete, NULL)
]) AS c;
