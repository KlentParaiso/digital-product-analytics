-- Grain: dimension x segment. Observed first_visit cohorts only. Exact day N and range D1-7 / D1-30.
-- Eligibility: last required day <= 2021-01-31 (D1: fv <= 01-30; D7/D1-7: fv <= 01-24; D30/D1-30: fv <= 01-01).
WITH c AS (
  SELECT user_pseudo_id, first_visit_date AS fv, cohort_week, acquisition_channel, first_device_category
  FROM `{{PROJECT_ID}}.ga4_analytics.users` WHERE has_first_visit
),
j AS (
  SELECT c.user_pseudo_id, ANY_VALUE(c.fv) AS fv, ANY_VALUE(c.cohort_week) AS cohort_week,
         ANY_VALUE(c.acquisition_channel) AS acquisition_channel, ANY_VALUE(c.first_device_category) AS device,
         IFNULL(LOGICAL_OR(a.activity_date = DATE_ADD(c.fv, INTERVAL 1 DAY)), FALSE) AS d1,
         IFNULL(LOGICAL_OR(a.activity_date = DATE_ADD(c.fv, INTERVAL 7 DAY)), FALSE) AS d7,
         IFNULL(LOGICAL_OR(a.activity_date = DATE_ADD(c.fv, INTERVAL 30 DAY)), FALSE) AS d30,
         IFNULL(LOGICAL_OR(a.activity_date <= DATE_ADD(c.fv, INTERVAL 7 DAY)), FALSE) AS r7,
         COUNT(a.activity_date) > 0 AS r30
  FROM c
  LEFT JOIN `{{PROJECT_ID}}.ga4_analytics.mdl_user_activity_daily` AS a
    ON a.user_pseudo_id = c.user_pseudo_id
   AND a.activity_date BETWEEN DATE_ADD(c.fv, INTERVAL 1 DAY) AND DATE_ADD(c.fv, INTERVAL 30 DAY)
  GROUP BY c.user_pseudo_id
)
SELECT g.dim, g.seg, COUNT(*) AS cohort_users,
  COUNTIF(fv <= DATE '2021-01-30') AS elig_d1, COUNTIF(fv <= DATE '2021-01-30' AND d1) AS ret_d1,
  COUNTIF(fv <= DATE '2021-01-24') AS elig_d7, COUNTIF(fv <= DATE '2021-01-24' AND d7) AS ret_d7,
  COUNTIF(fv <= DATE '2021-01-24' AND r7) AS ret_d1_7,
  COUNTIF(fv <= DATE '2021-01-01') AS elig_d30, COUNTIF(fv <= DATE '2021-01-01' AND d30) AS ret_d30,
  COUNTIF(fv <= DATE '2021-01-01' AND r30) AS ret_d1_30
FROM j, UNNEST(ARRAY<STRUCT<dim STRING, seg STRING>>[
  ('All', 'All'), ('cohort_week', CAST(cohort_week AS STRING)),
  ('acquisition_channel', acquisition_channel), ('first_device', device)]) AS g
GROUP BY 1, 2
ORDER BY 1, 2;
