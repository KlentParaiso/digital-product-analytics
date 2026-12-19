-- Event distribution. Results already verified by the author (see report); no need to re-run.
-- Stage counts here are independent totals, NOT a sequential funnel.
SELECT
  event_name,
  COUNT(*) AS events,
  COUNT(DISTINCT user_pseudo_id) AS distinct_user_pseudo_ids
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
GROUP BY event_name
ORDER BY events DESC;
