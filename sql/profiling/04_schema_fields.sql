-- Actual historical schema (metadata only). Compares first vs last shard to detect drift and
-- flags modern GA4 export fields that may not exist in this 2020-21 dataset.
-- Run this before any query that references a new field.
WITH cols AS (
  SELECT table_name, field_path, data_type
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.INFORMATION_SCHEMA.COLUMN_FIELD_PATHS`
  WHERE table_name IN ('events_20201101', 'events_20210131')
),
inventory AS (
  SELECT
    field_path,
    ANY_VALUE(data_type) AS data_type,
    COUNT(DISTINCT data_type) > 1 AS type_differs,
    LOGICAL_OR(table_name = 'events_20201101') AS in_first_shard,
    LOGICAL_OR(table_name = 'events_20210131') AS in_last_shard
  FROM cols
  GROUP BY field_path
),
modern_fields AS (
  SELECT field_path, TRUE AS is_modern
  FROM UNNEST([
    'collected_traffic_source', 'session_traffic_source_last_click', 'is_active_user',
    'batch_event_index', 'batch_ordering_id', 'batch_page_id', 'items.item_params', 'publisher'
  ]) AS field_path
)
SELECT
  field_path,
  data_type,
  IFNULL(type_differs, FALSE) AS type_differs,
  IFNULL(in_first_shard, FALSE) AS in_first_shard,
  IFNULL(in_last_shard, FALSE) AS in_last_shard,
  IFNULL(is_modern, FALSE) AS modern_field_check
FROM inventory
FULL OUTER JOIN modern_fields USING (field_path)
ORDER BY field_path;
