# Analytical data model (Phase 3)

All models are **views** in `{{PROJECT_ID}}.ga4_analytics` over the Phase 2 tables (no extra storage).
Rebuild: `.venv\Scripts\python.exe src\run_sql.py --execute "sql/models/*.sql"` after `sql/transform/`.
`mdl_*` views are user/session-level and stay in BigQuery. `rpt_*` views are aggregated for Power BI.

## Models
| View | Grain (unique key) | Purpose |
|---|---|---|
| `dim_date` | `date` (92 rows) | Calendar: month, Monday week, weekday, days to window end |
| `mdl_user_activity_daily` | `user_pseudo_id` × `activity_date` | Daily user activity (retention input) |
| `mdl_session_funnel` | `session_key` (sessions with ≥1 funnel event) | Sequential funnel timestamps and flags |
| `rpt_session_daily` | `session_date` × `device_category` × `session_channel` | Sessions, engagement, behavioural vs KPI conversion |
| `rpt_funnel_daily` | `session_date` × `device_category` × `session_channel` | Sequential step counts, checkout sub-steps, time sums |
| `rpt_checkout_summary` | `device_category` + `All` | Completion/abandonment rates, time-to-purchase quantiles |
| `rpt_acquisition_daily` | `first_seen_date` × `acquisition_channel` × `acquisition_medium` × `first_device_category` | First-user acquisition |
| `rpt_retention_cohort` | `cohort_date` × `day_n` (1, 7, 30) | Cohort size, eligible and retained users |
| `rpt_revenue_daily` | `transaction_date` × `device_category` × `session_channel` × `acquisition_channel` | KPI and excluded transactions/revenue |
| `rpt_kpi_summary` | `period` (`All`, `2020-11`, `2020-12`, `2021-01`) | Distinct counts and headline rates |

## Funnel rules (`mdl_session_funnel`)
- Steps: view_item → add_to_cart → begin_checkout → purchase, plus checkout sub-steps add_shipping_info → add_payment_info.
- Each step = **earliest** occurrence at or after the previous step's timestamp **in the same session**. Repeated events count once.
  If a stage is missing, progression stops. `session_start` is not required.
- Timestamp ties (equal `event_timestamp`) count as progression and are flagged (`has_timestamp_tie`).
- `reached_purchase` = any purchase event (behavioural). `reached_purchase_kpi` = a purchase event of a KPI-eligible transaction.
- `purchase_out_of_sequence` = session has a purchase event but did not reach it sequentially.

## Power BI relationships (single direction, many-to-one)
- `rpt_session_daily[session_date]`, `rpt_funnel_daily[session_date]`, `rpt_revenue_daily[transaction_date]`,
  `rpt_acquisition_daily[first_seen_date]`, `rpt_retention_cohort[cohort_date]` → `dim_date[date]`.
- Device and channel are text columns. Shared slicers need small dimension tables built in Power BI from distinct values.
- `rpt_checkout_summary` and `rpt_kpi_summary` are standalone (no relationships). Their values are already final.

## Metric formulas (always ratio of sums; never average row-level rates)
| Metric | Formula | Source |
|---|---|---|
| Engaged session rate | Σ engaged_sessions / Σ sessions | `rpt_session_daily` |
| Session conversion (KPI) | Σ sessions_with_kpi_transaction / Σ sessions | `rpt_session_daily` |
| Behavioural purchase session rate | Σ sessions_with_purchase_event / Σ sessions | `rpt_session_daily` |
| Funnel step rate | Σ s(n) / Σ s(n−1); overall = Σ s4 / Σ s1 | `rpt_funnel_daily` |
| Checkout completion / abandonment | Σ s4_purchase / Σ s3_begin_checkout; 1 − completion | `rpt_funnel_daily` / `rpt_checkout_summary` |
| Mean checkout → purchase time | Σ sum_sec_checkout_to_purchase / Σ s4_purchase | `rpt_funnel_daily` |
| Revenue, transactions | Σ kpi_revenue_usd, Σ kpi_transactions | `rpt_revenue_daily` |
| AOV | Σ kpi_revenue_usd / Σ kpi_transactions | `rpt_revenue_daily` |
| Purchasers, users, user conversion | precomputed distinct counts | `rpt_kpi_summary` (additive only in `rpt_acquisition_daily`, where each user appears once) |
| Day-N retention | Σ retained_users / Σ eligible_users for `day_n` = N | `rpt_retention_cohort` |

## Limitations
- The funnel is session-scoped. Journeys spanning sessions (view in one session, buy in another) appear as
  `purchase_out_of_sequence`, so sequential purchase counts understate total purchases.
- Retention counts activity on exactly day N, so cohorts near 2021-01-31 contribute only to eligible day-N values.
  `user_pseudo_id` is per device/browser, which deflates retention.
- Time-to-purchase quantiles use `APPROX_QUANTILES` (approximate).
- Users without an observed first_visit (12,840) are in acquisition and KPI totals but not in retention cohorts.
