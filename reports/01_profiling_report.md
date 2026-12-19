# Phase 1 — Data profiling report

**Status:** Complete. Baseline verified by the author; queries 03–07 executed locally via ADC
(BigQuery Sandbox, project `{{PROJECT_ID}}`, ~4.1 GiB processed). Aggregated outputs are in `reports/query_outputs/`.

## 1. Verified results (executed by the author in BigQuery Sandbox)
Source SQL: `sql/profiling/01_verified_baseline.sql`, `02_event_distribution.sql`.

| Metric | Value |
|---|---:|
| Total events | 4,295,584 |
| Distinct `user_pseudo_id` | 270,154 |
| Event types | 17 |
| Days (2020-11-01 → 2021-01-31) | 92 |
| Purchase events | 5,692 |
| Purchasing `user_pseudo_id` | 4,419 |

| Event | Events | Distinct user IDs |
|---|---:|---:|
| page_view | 1,350,428 | 269,792 |
| user_engagement | 1,058,721 | 213,004 |
| scroll | 493,072 | 138,098 |
| view_item | 386,068 | 61,252 |
| session_start | 354,970 | 267,116 |
| first_visit | 257,462 | 257,314 |
| view_promotion | 190,104 | 102,443 |
| add_to_cart | 58,543 | 12,545 |
| begin_checkout | 38,757 | 9,715 |
| select_item | 31,007 | 13,180 |
| view_search_results | 26,172 | 14,449 |
| add_shipping_info | 19,722 | 9,714 |
| add_payment_info | 13,899 | 5,751 |
| select_promotion | 9,450 | 8,164 |
| purchase | 5,692 | 4,419 |
| click | 1,446 | 1,010 |
| view_item_list | 71 | 44 |

## 2. Observations derived from verified results (arithmetic only, no new queries)
- **Reconciliation:** the 17 event counts sum exactly to 4,295,584. 92 days = complete daily coverage of the stated range.
- **Purchases:** 5,692 events from 4,419 user IDs (1.29 per purchaser). Section 3 resolves this at transaction level.
- **Purchaser share:** 4,419 / 270,154 = 1.64% of user IDs have ≥1 purchase event. This is a user-level share over 92 days,
  not a session conversion rate or a funnel result.
- **first_visit anomaly:** 257,462 events vs 257,314 users, so 148 extra first_visit events, meaning some IDs have >1 "first" visit.
- **Missing first_visit:** 12,840 user IDs (4.8%) have no first_visit event in the window. This is a data limitation:
  it may reflect pre-window activity, tracking gaps or obfuscation, and is not evidence of earlier visits.
  Cohort assignment must handle these users explicitly.
- **Session coverage:** 3,038 user IDs never log `session_start`, and 362 never log `page_view`.
- **Tracking gap:** `view_item_list` has only 71 events vs 31,007 `select_item`. List-view tracking looks incomplete,
  so a list-view → select step cannot be used in funnels.
- **Checkout stages:** begin_checkout (9,715 users) and add_shipping_info (9,714) are nearly equal, but these are
  independent counts. Step-to-step drop-off needs ordered journeys (Phase 4).
- Average 15.9 events per user ID; 1.33 `session_start` events per user ID with one.

## 3. Newly executed checks (queries 03–07)
| Query | Billed | Output |
|---|---:|---|
| 03 shard metadata | 0.000 GiB | `03_shard_metadata.csv` |
| 04 schema fields | 0.010 GiB | `04_schema_fields.csv` |
| 05 event quality / sessions | 1.640 GiB | `05_event_quality_sessions.csv` |
| 06 transactions / revenue | 1.068 GiB | `06_transactions_revenue.csv` |
| 07 event_params inventory | 1.367 GiB | `07_event_params_inventory.csv` |

**Metadata and schema (03, 04)**
- 92 shards (`events_20201101`–`events_20210131`), 4,295,584 rows (matches the verified baseline), 3.338 GiB.
- 108 field paths, identical in the first and last shard with no type differences.
- None of the 8 checked modern fields exist: `collected_traffic_source`, `session_traffic_source_last_click`,
  `is_active_user`, `batch_event_index`, `batch_ordering_id`, `batch_page_id`, `items.item_params`, `publisher`.
  Attribution must use the user-level `traffic_source` record or the `source`/`medium`/`campaign` event params.

**Events and sessions (05)**
| Check | Result |
|---|---:|
| Events missing `user_pseudo_id` / timestamp | 0 / 0 |
| Events with `user_id` | 0 (never populated) |
| Events missing `ga_session_id` / `ga_session_number` | 0 / 0 |
| Events with repeated param keys | 0 |
| Exact duplicate events (user, timestamp, name, params) | 0 |
| Same user + timestamp + event name collisions | 0 |
| Events with `user_properties` | 134 |
| Placeholder `device.category` | 0 |
| Placeholder `geo.country` | 32,208 (0.75%) |
| Placeholder `traffic_source.medium` (`''`, `<Other>`, `(not set)`, `(data deleted)`) | 911,399 (21.2%) |
| Sessions (`user_pseudo_id` + `ga_session_id`) | 360,129 |
| Sessions without `session_start` | 5,272 (1.46%) |
| Sessions with >1 `session_start` | 105 |
| Sessions spanning >1 `event_date` | 845 |
| Sessions with inconsistent `ga_session_number` | 0 |
| `ga_session_id` values shared by >1 user | 9,906 |

**Transactions and revenue (06)** (`purchase` events only; revenue in USD)
| Check | Result |
|---|---:|
| Purchase events / purchasing user IDs | 5,692 / 4,419 (matches baseline) |
| `transaction_id` NULL / empty / placeholder | 23 / 0 / 883 |
| Events with valid `transaction_id` | 4,786 (84.1%) |
| Distinct valid transaction IDs | 4,451 |
| Transaction IDs on >1 event (extra events) | 326 (335) |
| Transaction IDs across >1 user ID | 15 |
| Transaction IDs with conflicting revenue | 15 |
| `purchase_revenue_in_usd` NULL / zero / negative | 0 / 450 / 0 |
| `purchase_revenue` ≠ `purchase_revenue_in_usd` | 450 |
| `event_value_in_usd` populated | 5,242 |
| Purchases with no items | 2 |
| Order revenue ≠ sum of item revenue (> $0.01) | 1,001 (17.6%) |
| Order quantity ≠ sum of item quantity | 0 |
| Item rows on purchases / with placeholder `item_name` | 16,003 / 448 |
| Revenue: all purchase events | $362,165 |
| Revenue: events with valid transaction ID | $330,348 |
| Revenue: deduplicated by transaction ID (max per ID) | $308,200 |
| Item revenue: all purchase events | $362,110 |

Revenue totals depend on the deduplication rule: $362,165 → $308,200 (−14.9%).
All revenue sums returned whole-dollar values.

**Nested `event_params` (07)**: 34 keys.
- `ga_session_id`, `ga_session_number` and `page_location` are on all 4,295,584 events, with session IDs stored as `int_value`.
- Mixed value types: `session_engaged` (3,682,921 string / 313,391 int), `transaction_id` (4,786 string / 456 int),
  `value` (1,832 int / 3,410 double) and `tax` (455 int / 4,787 double). Extraction must coalesce types.
- Keys present with no value in any type: `all_data`, `gclid`, `gclsrc`, `dclid`. `page_referrer` has values on 1,127,778 of 3,206,512 rows.
- Purchase-only params (`transaction_id`, `value`, `tax`, `payment_type`) appear 5,242 times, which is 450 fewer than purchase events.
- Placeholder strings: `source` 175,517, `campaign` 115,969, `medium` 88,572.

## 4. Pending checks
None for Phase 1.

## 5. Data-quality concerns for Phase 2
1. **Transactions:** 906 purchase events (15.9%) lack a valid `transaction_id`, and 326 IDs repeat across events.
   Revenue and order KPIs need an explicit deduplication rule. Event-count totals overstate revenue by up to 14.9%.
2. **450 anomalous purchases:** 450 events have zero USD revenue, 450 differ between local and USD revenue,
   and 450 lack purchase params. The matching counts suggest the same events, but that overlap was not verified.
3. **Order vs item revenue:** 17.6% of purchases do not reconcile, consistent with the documented obfuscation.
   Choose one revenue source per KPI.
4. **Sessions:** use the composite key, because 9,906 `ga_session_id` values are shared across users.
   5,272 sessions lack `session_start`, and 845 cross midnight, so do not split sessions by `event_date`.
5. **Attribution:** no modern traffic-source fields exist, and 21.2% of `traffic_source.medium` values are placeholders.
6. **Tracking gaps:** `view_item_list` (71 events). `user_id` is never populated, so users are device/browser IDs.
7. **Cohorts:** 12,840 user IDs have no `first_visit`, and 148 extra `first_visit` events exist.
   `user_first_touch_timestamp` (in the schema, not yet profiled) may help. Treat missing first_visit as a limitation.
   Also apply right-censoring for late-January cohorts.
