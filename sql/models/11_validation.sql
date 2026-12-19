-- Phase 3 model validation: grain uniqueness, reconciliation with Phase 2, funnel monotonicity,
-- retention denominators and rate bounds. Expected values come from Phase 2 validation.
WITH
dd AS (SELECT COUNT(*) AS n FROM `{{PROJECT_ID}}.ga4_analytics.dim_date`),
ua AS (
  SELECT COUNT(*) AS n, COUNT(DISTINCT FORMAT('%s|%t', user_pseudo_id, activity_date)) AS k, SUM(events) AS events
  FROM `{{PROJECT_ID}}.ga4_analytics.mdl_user_activity_daily`
),
fm AS (
  SELECT COUNT(*) AS n, COUNT(DISTINCT session_key) AS k,
         COUNTIF(purchase_out_of_sequence) AS out_of_seq, COUNTIF(has_timestamp_tie) AS ties,
         COUNTIF(reached_purchase AND NOT has_session_start) AS purchase_no_start
  FROM `{{PROJECT_ID}}.ga4_analytics.mdl_session_funnel`
),
sd AS (
  SELECT COUNT(*) AS n, COUNT(DISTINCT FORMAT('%t|%s|%s', session_date, device_category, session_channel)) AS k,
         SUM(sessions) AS sessions, SUM(events) AS events, SUM(kpi_transactions) AS tx,
         CAST(ROUND(SUM(kpi_revenue_usd), 2) AS NUMERIC) AS rev
  FROM `{{PROJECT_ID}}.ga4_analytics.rpt_session_daily`
),
fd AS (
  SELECT COUNT(*) AS n, COUNT(DISTINCT FORMAT('%t|%s|%s', session_date, device_category, session_channel)) AS k,
         SUM(s1_view_item) AS s1, SUM(s2_add_to_cart) AS s2, SUM(s3_begin_checkout) AS s3,
         SUM(s3a_add_shipping_info) AS s3a, SUM(s3b_add_payment_info) AS s3b,
         SUM(s4_purchase) AS s4, SUM(s4_purchase_kpi) AS s4k,
         COUNTIF(NOT (s1_view_item >= s2_add_to_cart AND s2_add_to_cart >= s3_begin_checkout
                      AND s3_begin_checkout >= s4_purchase AND s4_purchase >= s4_purchase_kpi
                      AND s3_begin_checkout >= s3a_add_shipping_info
                      AND s3a_add_shipping_info >= s3b_add_payment_info)) AS non_monotonic
  FROM `{{PROJECT_ID}}.ga4_analytics.rpt_funnel_daily`
),
ck AS (
  SELECT COUNTIF(completion_rate NOT BETWEEN 0 AND 1 OR abandonment_rate NOT BETWEEN 0 AND 1) AS bad_rates,
         SUM(IF(device_category = 'All', checkout_sessions, 0)) AS all_rows,
         SUM(IF(device_category != 'All', checkout_sessions, 0)) AS device_rows,
         CAST(ROUND(MAX(IF(device_category = 'All', completion_rate, NULL)), 4) AS NUMERIC) AS completion,
         CAST(MAX(IF(device_category = 'All', median_sec_checkout_to_purchase, NULL)) AS NUMERIC) AS median_sec
  FROM `{{PROJECT_ID}}.ga4_analytics.rpt_checkout_summary`
),
ac AS (
  SELECT COUNT(*) AS n,
         COUNT(DISTINCT FORMAT('%t|%s|%s|%s', first_seen_date, acquisition_channel, acquisition_medium, first_device_category)) AS k,
         SUM(users) AS users, SUM(kpi_transactions) AS tx, CAST(ROUND(SUM(kpi_revenue_usd), 2) AS NUMERIC) AS rev,
         SUM(purchasers) AS purchasers
  FROM `{{PROJECT_ID}}.ga4_analytics.rpt_acquisition_daily`
),
rt AS (
  SELECT COUNT(*) AS n, COUNT(DISTINCT FORMAT('%t|%d', cohort_date, day_n)) AS k,
         SUM(IF(day_n = 1, cohort_users, 0)) AS cohort_users,
         SUM(IF(day_n = 7, eligible_users, 0)) AS elig7,
         SUM(IF(day_n = 30, eligible_users, 0)) AS elig30,
         COUNTIF(eligible_users > cohort_users OR retained_users > eligible_users) AS bad_rows,
         CAST(ROUND(SAFE_DIVIDE(SUM(IF(day_n = 1, retained_users, 0)), SUM(IF(day_n = 1, eligible_users, 0))), 4) AS NUMERIC) AS d1,
         CAST(ROUND(SAFE_DIVIDE(SUM(IF(day_n = 7, retained_users, 0)), SUM(IF(day_n = 7, eligible_users, 0))), 4) AS NUMERIC) AS d7,
         CAST(ROUND(SAFE_DIVIDE(SUM(IF(day_n = 30, retained_users, 0)), SUM(IF(day_n = 30, eligible_users, 0))), 4) AS NUMERIC) AS d30
  FROM `{{PROJECT_ID}}.ga4_analytics.rpt_retention_cohort`
),
rv AS (
  SELECT COUNT(*) AS n,
         COUNT(DISTINCT FORMAT('%t|%s|%s|%s', transaction_date, device_category, session_channel, acquisition_channel)) AS k,
         SUM(kpi_transactions) AS tx, CAST(ROUND(SUM(kpi_revenue_usd), 2) AS NUMERIC) AS rev,
         SUM(excluded_transactions) AS ex_tx, CAST(ROUND(SUM(excluded_revenue_usd), 2) AS NUMERIC) AS ex_rev
  FROM `{{PROJECT_ID}}.ga4_analytics.rpt_revenue_daily`
),
kp AS (
  SELECT
    MAX(IF(period = 'All', events, NULL)) AS events, MAX(IF(period = 'All', users, NULL)) AS users,
    MAX(IF(period = 'All', sessions, NULL)) AS sessions, MAX(IF(period = 'All', purchase_events, NULL)) AS purchase_events,
    MAX(IF(period = 'All', kpi_transactions, NULL)) AS tx,
    CAST(ROUND(MAX(IF(period = 'All', kpi_revenue_usd, NULL)), 2) AS NUMERIC) AS rev,
    MAX(IF(period = 'All', purchasers, NULL)) AS purchasers,
    CAST(ROUND(MAX(IF(period = 'All', aov_usd, NULL)), 2) AS NUMERIC) AS aov,
    CAST(ROUND(MAX(IF(period = 'All', session_conversion_rate, NULL)), 4) AS NUMERIC) AS scr,
    CAST(ROUND(MAX(IF(period = 'All', user_conversion_rate, NULL)), 4) AS NUMERIC) AS ucr,
    SUM(IF(period != 'All', kpi_transactions, 0)) AS monthly_tx,
    COUNTIF(period != 'All') AS months,
    COUNTIF(NOT (engaged_session_rate BETWEEN 0 AND 1 AND session_conversion_rate BETWEEN 0 AND 1
                 AND user_conversion_rate BETWEEN 0 AND 1)) AS bad_rates
  FROM `{{PROJECT_ID}}.ga4_analytics.rpt_kpi_summary`
),
us AS (SELECT COUNTIF(kpi_transactions > 0) AS purchasers FROM `{{PROJECT_ID}}.ga4_analytics.users`)
SELECT c.check_name, c.actual, c.expected,
  CASE WHEN c.expected IS NULL THEN 'info' WHEN c.actual = c.expected THEN 'pass' ELSE 'FAIL' END AS status
FROM dd, ua, fm, sd, fd, ck, ac, rt, rv, kp, us,
UNNEST(ARRAY<STRUCT<check_name STRING, actual NUMERIC, expected NUMERIC>>[
  ('dim_date rows', dd.n, 92),
  ('user_activity rows = distinct user x date', ua.n, ua.k),
  ('user_activity events = source events', ua.events, 4295584),
  ('session_funnel rows = distinct sessions', fm.n, fm.k),
  ('session_daily rows = distinct grain', sd.n, sd.k),
  ('session_daily sessions', sd.sessions, 360129),
  ('session_daily events', sd.events, 4295584),
  ('session_daily KPI transactions', sd.tx, 4436),
  ('session_daily KPI revenue', sd.rev, 306678),
  ('funnel_daily rows = distinct grain', fd.n, fd.k),
  ('funnel rows with increasing step counts', fd.non_monotonic, 0),
  ('funnel s1 view_item sessions', fd.s1, NULL),
  ('funnel s2 add_to_cart sessions', fd.s2, NULL),
  ('funnel s3 begin_checkout sessions', fd.s3, NULL),
  ('funnel s3a add_shipping_info sessions', fd.s3a, NULL),
  ('funnel s3b add_payment_info sessions', fd.s3b, NULL),
  ('funnel s4 purchase sessions (behavioural)', fd.s4, NULL),
  ('funnel s4 purchase sessions (KPI transaction)', fd.s4k, NULL),
  ('funnel sessions with purchase out of sequence', fm.out_of_seq, NULL),
  ('funnel sessions with timestamp ties', fm.ties, NULL),
  ('funnel purchase sessions without session_start', fm.purchase_no_start, NULL),
  ('checkout rates outside 0-1', ck.bad_rates, 0),
  ('checkout All = sum of devices', ck.all_rows, ck.device_rows),
  ('checkout completion rate (All)', ck.completion, NULL),
  ('checkout median sec to purchase (All, approx)', ck.median_sec, NULL),
  ('acquisition rows = distinct grain', ac.n, ac.k),
  ('acquisition users', ac.users, 270154),
  ('acquisition KPI transactions', ac.tx, 4436),
  ('acquisition KPI revenue', ac.rev, 306678),
  ('acquisition purchasers = users table purchasers', ac.purchasers, us.purchasers),
  ('retention rows = distinct grain', rt.n, rt.k),
  ('retention cohort users (observed first_visit)', rt.cohort_users, 257314),
  ('retention D7 eligible = Phase 2 complete windows', rt.elig7, 238649),
  ('retention D30 eligible = Phase 2 complete windows', rt.elig30, 170413),
  ('retention rows with retained > eligible > cohort', rt.bad_rows, 0),
  ('retention D1 rate', rt.d1, NULL),
  ('retention D7 rate', rt.d7, NULL),
  ('retention D30 rate', rt.d30, NULL),
  ('revenue_daily rows = distinct grain', rv.n, rv.k),
  ('revenue_daily KPI transactions', rv.tx, 4436),
  ('revenue_daily KPI revenue', rv.rev, 306678),
  ('revenue_daily excluded transactions', rv.ex_tx, 15),
  ('revenue_daily excluded revenue', rv.ex_rev, 962),
  ('kpi_summary events', kp.events, 4295584),
  ('kpi_summary users', kp.users, 270154),
  ('kpi_summary sessions', kp.sessions, 360129),
  ('kpi_summary purchase events (behavioural)', kp.purchase_events, 5692),
  ('kpi_summary KPI transactions', kp.tx, 4436),
  ('kpi_summary KPI revenue', kp.rev, 306678),
  ('kpi_summary purchasers = users table purchasers', kp.purchasers, us.purchasers),
  ('kpi_summary monthly transactions sum', kp.monthly_tx, 4436),
  ('kpi_summary months', kp.months, 3),
  ('kpi_summary rates outside 0-1', kp.bad_rates, 0),
  ('AOV USD (All)', kp.aov, NULL),
  ('session conversion rate (All)', kp.scr, NULL),
  ('user conversion rate (All)', kp.ucr, NULL)
]) AS c;
