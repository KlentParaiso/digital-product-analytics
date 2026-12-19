-- Grain: one row per calendar date in the observation window (92 rows). No table scan.
CREATE OR REPLACE VIEW `{{PROJECT_ID}}.ga4_analytics.dim_date` AS
SELECT
  d AS date,
  FORMAT_DATE('%Y-%m', d) AS month,
  DATE_TRUNC(d, WEEK(MONDAY)) AS week_start,
  FORMAT_DATE('%a', d) AS weekday,
  EXTRACT(DAYOFWEEK FROM d) IN (1, 7) AS is_weekend,
  DATE_DIFF(DATE '2021-01-31', d, DAY) AS days_to_window_end
FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2020-11-01', DATE '2021-01-31')) AS d;
