-- Grain: cohort_date (observed first_visit date) x day_n (1, 7, 30). Users without first_visit are excluded.
-- Retained on day N = active on exactly first_visit_date + N. eligible_users = 0 when day N falls after 2021-01-31.
-- Rate = SUM(retained_users) / SUM(eligible_users) over any filter.
CREATE OR REPLACE VIEW `{{PROJECT_ID}}.ga4_analytics.rpt_retention_cohort` AS
WITH c AS (
  SELECT user_pseudo_id, first_visit_date FROM `{{PROJECT_ID}}.ga4_analytics.users` WHERE has_first_visit
)
SELECT
  c.first_visit_date AS cohort_date,
  DATE_TRUNC(c.first_visit_date, WEEK(MONDAY)) AS cohort_week,
  day_n,
  COUNT(*) AS cohort_users,
  COUNTIF(DATE_ADD(c.first_visit_date, INTERVAL day_n DAY) <= DATE '2021-01-31') AS eligible_users,
  COUNTIF(DATE_ADD(c.first_visit_date, INTERVAL day_n DAY) <= DATE '2021-01-31' AND a.user_pseudo_id IS NOT NULL)
    AS retained_users
FROM c
CROSS JOIN UNNEST([1, 7, 30]) AS day_n
LEFT JOIN `{{PROJECT_ID}}.ga4_analytics.mdl_user_activity_daily` AS a  -- unique per user x date: no fan-out
  ON a.user_pseudo_id = c.user_pseudo_id AND a.activity_date = DATE_ADD(c.first_visit_date, INTERVAL day_n DAY)
GROUP BY 1, 2, 3;
