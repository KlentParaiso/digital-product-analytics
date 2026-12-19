-- Shard inventory from table metadata (no table scan). Cross-checks row total and date coverage.
SELECT
  COUNT(*) AS shard_tables,
  MIN(table_id) AS first_shard,
  MAX(table_id) AS last_shard,
  DATE_DIFF(PARSE_DATE('%Y%m%d', SUBSTR(MAX(table_id), 8)),
            PARSE_DATE('%Y%m%d', SUBSTR(MIN(table_id), 8)), DAY) + 1 AS calendar_days_spanned,
  SUM(row_count) AS total_rows,
  ROUND(SUM(size_bytes) / POW(1024, 3), 3) AS total_size_gib
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.__TABLES__`
WHERE STARTS_WITH(table_id, 'events_');
