-- Missing values, session identifiers and duplicate risk in one pass (one row per metric).
-- Session key = user_pseudo_id + ga_session_id (ga_session_id alone is not unique across users).
-- event_params are read with scalar subqueries: one row per event, no fan-out.
WITH e AS (
  SELECT
    user_pseudo_id,
    user_id,
    event_name,
    event_date,
    event_timestamp,
    device.category AS device_category,
    geo.country AS country,
    traffic_source.medium AS medium,
    ARRAY_LENGTH(user_properties) AS n_user_properties,
    (SELECT COUNT(*) FROM UNNEST(event_params) WHERE key = 'ga_session_id') AS n_session_id_keys,
    (SELECT COALESCE(value.int_value, SAFE_CAST(value.string_value AS INT64))
       FROM UNNEST(event_params) WHERE key = 'ga_session_id' LIMIT 1) AS ga_session_id,
    (SELECT COALESCE(value.int_value, SAFE_CAST(value.string_value AS INT64))
       FROM UNNEST(event_params) WHERE key = 'ga_session_number' LIMIT 1) AS ga_session_number,
    (SELECT COUNT(*) - COUNT(DISTINCT key) FROM UNNEST(event_params)) AS n_repeated_keys,
    FARM_FINGERPRINT(TO_JSON_STRING(event_params)) AS params_fingerprint
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
),
event_level AS (
  SELECT
    COUNT(*) AS events,
    COUNTIF(IFNULL(user_pseudo_id, '') = '') AS events_missing_user_pseudo_id,
    COUNTIF(user_id IS NOT NULL) AS events_with_user_id,
    COUNTIF(event_timestamp IS NULL) AS events_missing_timestamp,
    COUNTIF(ga_session_id IS NULL) AS events_missing_ga_session_id,
    COUNT(DISTINCT IF(ga_session_id IS NULL, user_pseudo_id, NULL)) AS users_with_events_missing_ga_session_id,
    COUNTIF(n_session_id_keys > 1) AS events_repeated_ga_session_id_key,
    COUNTIF(ga_session_number IS NULL) AS events_missing_ga_session_number,
    COUNTIF(n_repeated_keys > 0) AS events_with_repeated_param_keys,
    COUNTIF(n_user_properties > 0) AS events_with_user_properties,
    COUNTIF(IFNULL(device_category, '') IN ('', '<Other>', '(not set)')) AS events_placeholder_device_category,
    COUNTIF(IFNULL(country, '') IN ('', '<Other>', '(not set)')) AS events_placeholder_country,
    COUNTIF(IFNULL(medium, '') IN ('', '<Other>', '(not set)', '(data deleted)')) AS events_placeholder_medium
  FROM e
),
sessions AS (
  SELECT
    user_pseudo_id,
    ga_session_id,
    COUNTIF(event_name = 'session_start') AS n_session_start,
    COUNT(DISTINCT event_date) AS n_dates,
    COUNT(DISTINCT ga_session_number) AS n_session_numbers
  FROM e
  WHERE ga_session_id IS NOT NULL
  GROUP BY user_pseudo_id, ga_session_id
),
session_level AS (
  SELECT
    COUNT(*) AS sessions,
    COUNTIF(n_session_start = 0) AS sessions_without_session_start,
    COUNTIF(n_session_start > 1) AS sessions_multiple_session_start,
    COUNTIF(n_dates > 1) AS sessions_spanning_multiple_dates,
    COUNTIF(n_session_numbers > 1) AS sessions_inconsistent_session_number
  FROM sessions
),
shared_ids AS (
  SELECT COUNTIF(n_users > 1) AS ga_session_ids_shared_across_users
  FROM (
    SELECT ga_session_id, COUNT(DISTINCT user_pseudo_id) AS n_users
    FROM e WHERE ga_session_id IS NOT NULL GROUP BY ga_session_id
  )
),
exact_dupes AS (
  -- Same user, timestamp, event name and identical event_params.
  SELECT IFNULL(SUM(n - 1), 0) AS exact_duplicate_extra_rows
  FROM (SELECT COUNT(*) AS n FROM e GROUP BY user_pseudo_id, event_timestamp, event_name, params_fingerprint)
),
timestamp_collisions AS (
  -- Weaker key: same user, timestamp and event name (params may differ).
  SELECT IFNULL(SUM(n - 1), 0) AS same_user_timestamp_event_extra_rows
  FROM (SELECT COUNT(*) AS n FROM e GROUP BY user_pseudo_id, event_timestamp, event_name)
)
SELECT metric, value
FROM (
  SELECT * FROM event_level
  CROSS JOIN session_level CROSS JOIN shared_ids CROSS JOIN exact_dupes CROSS JOIN timestamp_collisions
)
UNPIVOT (value FOR metric IN (
  events, events_missing_user_pseudo_id, events_with_user_id, events_missing_timestamp,
  events_missing_ga_session_id, users_with_events_missing_ga_session_id, events_repeated_ga_session_id_key,
  events_missing_ga_session_number, events_with_repeated_param_keys, events_with_user_properties,
  events_placeholder_device_category, events_placeholder_country, events_placeholder_medium,
  sessions, sessions_without_session_start, sessions_multiple_session_start,
  sessions_spanning_multiple_dates, sessions_inconsistent_session_number,
  ga_session_ids_shared_across_users, exact_duplicate_extra_rows, same_user_timestamp_event_extra_rows
));
