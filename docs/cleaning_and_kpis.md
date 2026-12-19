# Cleaning rules, table grain and KPI definitions (Phase 2)

Dataset: `{{PROJECT_ID}}.ga4_analytics` (US). Rebuild after the Sandbox 60-day expiry with:
`.venv\Scripts\python.exe src\run_sql.py --execute "sql/transform/0[0-6]_*.sql"` (≈5.1 GiB processed).
Tables are clustered, not date-partitioned: Sandbox partition expiry is relative to the partition date and
would drop 2020–21 partitions on creation. No DML is used.

## Tables
| Table | Grain | Rows | Built from |
|---|---|---:|---|
| `events_clean` | one source event | 4,295,584 | source `events_*` |
| `sessions` | `user_pseudo_id` + `ga_session_id` | 360,129 | `events_clean` |
| `transactions` | valid `transaction_id` | 4,451 | `events_clean` (purchase, valid ID) |
| `users` | `user_pseudo_id` | 270,154 | `events_clean` + `transactions` |

## Cleaning decisions
1. **No event removed.** `event_params` and `items` are read via scalar subqueries, so grain is unchanged.
   Phase 1 found no repeated param keys, so each subquery returns at most one value (otherwise the build fails).
2. **Mixed types:** `session_engaged` = `COALESCE(int_value, SAFE_CAST(string_value AS INT64))`. Other used keys are single-typed.
3. **Placeholders:** NULL/`''` → `(missing)`; `(not set)`/`(data deleted)` → `(not set)`; `<Other>` → `(other)`
   (obfuscated bucket, kept distinct from missing). `(direct)`, `(none)`, `organic`, etc. are preserved.
4. **Sessions:** key = `user_pseudo_id.ga_session_id`. Sessions without `session_start` are kept and flagged.
   Cross-midnight sessions stay whole; `session_date` = date of the first event.
   Session traffic = first non-missing `source/medium/campaign` event param in the session; none → `Unknown`.
5. **Transactions:** valid = non-NULL, non-empty, not `(not set)`/`<Other>`. Canonical record = earliest purchase
   event per ID (tie-break: bundle sequence, user ID, revenue). Duplicates are counted, not summed.
   `is_kpi_eligible = false` for cross-user ID collisions or conflicting revenue (> $0.01 range, or mixed NULL/non-NULL).
6. **Invalid-ID purchases (906 events)** stay in `events_clean` for behavioural analysis and are excluded from
   transaction KPIs. They include the 450 zero-revenue/no-param anomaly events (see report).
7. **Revenue:** `ecommerce.purchase_revenue_in_usd` only. `revenue_status` = positive / zero / missing.
   No item-revenue substitution and no imputation. `item_revenue_mismatch` flags |order − item revenue| > $0.01.
8. **Cohorts:** only users with an observed `first_visit` get `cohort_week`/`cohort_month` (earliest first_visit).
   Users without one get no cohort and are not treated as returning. `cohort_status` also flags multiple
   first_visit events and events before first_visit. `days_observable` = days to 2021-01-31;
   `d7_window_complete` / `d30_window_complete` mark right-censoring.
9. **Acquisition:** `traffic_source` is first-user acquisition, taken from the user's first event, and is never
   used for session attribution. `acquisition_variants` counts users whose value changes across events (obfuscation).

## KPI definitions
| KPI | Definition |
|---|---|
| Users | distinct `user_pseudo_id` (device/browser, not person) |
| Sessions | rows in `sessions` |
| Engaged session rate | sessions with `is_engaged` / sessions |
| Transactions | `transactions` where `is_kpi_eligible` |
| Revenue (USD) | SUM(`revenue_usd`) of KPI transactions |
| AOV | Revenue / KPI transactions with non-missing revenue (zero-revenue orders stay in the denominator) |
| Purchasers | users with `kpi_transactions` ≥ 1 |
| User purchase conversion | purchasers / users |
| Session purchase conversion | sessions containing a KPI transaction / sessions |
| Funnel steps | ordered event sequences per session/user from `events_clean`; purchase step may use all purchase events (behaviour), labelled separately from transaction KPIs |
| Retention (day N = 1, 7, 30) | cohort users active on first_visit_date + N / eligible cohort users (day N ≤ 2021-01-31); see `docs/data_model.md` |
| Range retention (D1–7, D1–30) | cohort users active on any day 1..N after first_visit / eligible cohort users; a different metric from exact-day retention (Phase 4) |
| Strict checkout completion | strict-funnel sessions (view → cart → checkout in order) with a later purchase / strict checkout sessions |
| All-checkout completion | sessions with any begin_checkout and a purchase after the first one / those sessions |
| 7-day purchase rate | users completing view → cart → checkout → purchase within 7 days of their first product view / users whose first view is ≤ 2021-01-24 |
| Repeat purchaser share | purchasers with ≥ 2 KPI transactions / purchasers |
