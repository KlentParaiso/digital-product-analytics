-- Nested event_params inventory: which keys exist, on which events, and in which value type.
-- Counts are PARAMETER ROWS (intentional unnest), not events; never join these to event-level metrics.
SELECT
  p.key,
  COUNT(*) AS param_rows,
  COUNT(DISTINCT e.event_name) AS event_types,
  STRING_AGG(DISTINCT e.event_name, ', ' ORDER BY e.event_name) AS event_names,
  COUNTIF(p.value.string_value IS NOT NULL) AS string_values,
  COUNTIF(p.value.int_value IS NOT NULL) AS int_values,
  COUNTIF(p.value.float_value IS NOT NULL) AS float_values,
  COUNTIF(p.value.double_value IS NOT NULL) AS double_values,
  COUNTIF(p.value.string_value IN ('', '<Other>', '(not set)')) AS placeholder_strings
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*` AS e,
  UNNEST(e.event_params) AS p
WHERE _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
GROUP BY p.key
ORDER BY param_rows DESC;
