# Data source, schema and limitations

## Provenance
| Item | Detail |
|---|---|
| Dataset | `bigquery-public-data.ga4_obfuscated_sample_ecommerce` |
| Tables | Daily shards `events_YYYYMMDD`, queried as `events_*` with `_TABLE_SUFFIX` filters |
| Coverage | 2020-11-01 to 2021-01-31 (92 days, verified by the author) |
| Origin | Google Merchandise Store, "an online store that sells Google-branded merchandise" |
| Publisher | Google, via the BigQuery public datasets program |
| Official docs | [Demo dataset](https://developers.google.com/analytics/bigquery/web-ecommerce-demo-dataset) · [GA4 export schema](https://support.google.com/analytics/answer/7029846) · [BigQuery Sandbox](https://docs.cloud.google.com/bigquery/docs/sandbox) |
| Access | Queried from GCP project `{{PROJECT_ID}}` in BigQuery Sandbox (no billing) |

## Official disclosures (quoted from the dataset page)
- "This dataset contains obfuscated data that emulates what a real world dataset would look like."
- "Certain fields will contain placeholder values including `<Other>`, `NULL`, and `''`."
- "Due to obfuscation, internal consistency of the dataset might be somewhat limited."
- It "can not be compared to the Google Analytics Demo Account … as the data is different."

## Schema
The dataset is a 2020–21 GA4 export. The current export schema documents fields that may not exist
in it (`collected_traffic_source`, `session_traffic_source_last_click`, `is_active_user`,
`batch_event_index`, `batch_ordering_id`, `batch_page_id`, `items.item_params`, `publisher`). The help
page gives no date for when each was added, so their presence is checked from table metadata, not assumed.

**Verified** by `04_schema_fields.sql` (output: `reports/query_outputs/04_schema_fields.csv`):
- 108 field paths, identical in the first and last shard with no type drift.
- Top-level columns: `event_date`, `event_timestamp`, `event_name`, `event_params`, `event_previous_timestamp`,
  `event_value_in_usd`, `event_bundle_sequence_id`, `event_server_timestamp_offset`, `user_id`, `user_pseudo_id`,
  `privacy_info`, `user_properties`, `user_first_touch_timestamp`, `user_ltv`, `device`, `geo`, `app_info`,
  `traffic_source`, `stream_id`, `platform`, `event_dimensions`, `ecommerce`, `items`.
- **Absent:** `collected_traffic_source`, `session_traffic_source_last_click`, `is_active_user`, `batch_event_index`,
  `batch_ordering_id`, `batch_page_id`, `items.item_params`, `publisher`.
- `ga_session_id` / `ga_session_number` are `event_params` keys with `int_value`, present on every event. Several other
  keys mix value types (see `07_event_params_inventory.csv`).

## Analytical units
| Unit | Definition | Notes |
|---|---|---|
| Event | One row in `events_*` | Counts can include duplicates (checked in query 05) |
| User | Distinct `user_pseudo_id` | Pseudonymous device/browser ID, not a person; cross-device users are split |
| Session | Distinct `user_pseudo_id` + `ga_session_id` | `ga_session_id` alone is not unique across users |
| Transaction | Distinct valid `ecommerce.transaction_id` on `purchase` events | Placeholder/missing IDs checked in query 06 |

## Limitations
1. Obfuscated sample: absolute values, revenue and ratios are illustrative, not the store's real performance.
2. Placeholder values (`<Other>`, `NULL`, `''`) can affect dimensions such as country, medium and item names.
3. Limited internal consistency: event stages, item and order totals may not reconcile.
4. Three months only: users first seen before 2020-11-01 are left-censored; late-January cohorts have short
   observation windows (right-censored). Holiday season (Nov–Dec) is not representative of a full year.
5. Web stream only; `user_pseudo_id` is per browser/device, so users and retention are approximations.
6. Stage event counts are independent totals. Sequential funnels require ordered user/session journeys.

## BigQuery Sandbox constraints (official)
- 1 TiB of processed query data per month; 10 GiB lifetime storage (not refunded on deletion).
- All tables, views and partitions expire after 60 days.
- Not supported: DML, streaming, continuous queries, Data Transfer Service, edition-only features.
- Consequence: Phase 2+ models use `CREATE TABLE … AS SELECT` or views in a project dataset and must be
  reproducible from SQL in this repo, because they expire.

## Publication permissions
Checked on 2026-12-19. Public access to a dataset is **not** treated as permission to redistribute it.

| Source | What it says |
|---|---|
| [GA4 demo dataset page](https://developers.google.com/analytics/bigquery/web-ecommerce-demo-dataset) | The dataset is "available through the BigQuery Public Datasets program". No licence or terms-of-use statement for the data. |
| [Analytics Help: BigQuery sample dataset](https://support.google.com/analytics/answer/10937659) | Points to the page above; only the generic Google Privacy Policy and Terms of Service in the footer. |
| [BigQuery public datasets](https://docs.cloud.google.com/bigquery/public-data) | "Google pays for the storage of these datasets and provides public access to the data using a project." Per-dataset details are in Cloud Marketplace. Questions go to bq-public-data@google.com. No redistribution terms. |
| [Google Developers site policies](https://developers.google.com/terms/site-policies) | Page *content* is "licensed under the Creative Commons Attribution 4.0 License". This covers documentation text, not the dataset. |
| [Cloud Marketplace listing](https://console.cloud.google.com/marketplace/product/bigquery-public-data/ga4-obfuscated-sample-ecommerce) | Not verified: it requires a signed-in browser. This is the most likely place for dataset-specific terms. |

**Decision:** redistribution rights for derived data are unconfirmed, so derived files stay local and are git-ignored:
`data/powerbi/`, `reports/query_outputs/`, `reports/figures/` and dashboard screenshots (`docs/images/`). The repository
publishes original SQL, code and documentation, which quotes summary statistics with attribution. Row-, user- and
session-level data are never published.

**Rights:** the [MIT License](../LICENSE) covers the original code and documentation only, not the dataset or data derived
from it. To publish derived files later, first confirm the Marketplace listing terms (or ask bq-public-data@google.com),
then remove the corresponding `.gitignore` entries.