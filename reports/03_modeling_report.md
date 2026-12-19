# Phase 3 — Analytical modelling report

**Status:** Complete. 10 views built in `{{PROJECT_ID}}.ga4_analytics`. 38/38 pass/fail checks pass and 18 values are
reported for information. Output: `reports/query_outputs/11_validation.csv`. Model reference: `docs/data_model.md`.

## Reconciliation with Phase 2
| Measure | Expected | Views reconciled |
|---|---:|---|
| Events | 4,295,584 | user_activity, session_daily, kpi_summary |
| Users | 270,154 | acquisition, kpi_summary |
| Sessions | 360,129 | session_daily, kpi_summary |
| KPI transactions | 4,436 | session_daily, acquisition, revenue_daily, kpi_summary (and the monthly sum) |
| KPI revenue | $306,678 | session_daily, acquisition, revenue_daily, kpi_summary |
| Excluded transactions | 15 / $962 | revenue_daily |
| Behavioural purchase events | 5,692 | kpi_summary |

Grain uniqueness passes for every view: rows = distinct keys. Revenue and transaction totals are identical across all
joined views, so no join multiplies rows.

## Key validated results
| Metric | Value |
|---|---:|
| Purchasers (KPI transactions) | 3,692 |
| AOV | $69.13 |
| Session conversion (KPI) | 1.12% |
| User conversion (KPI) | 1.37% |

**Sequential session funnel** (sessions): view_item 77,020 → add_to_cart 15,167 → begin_checkout 5,416 →
purchase 2,834 (KPI-transaction purchase 2,546). Checkout sub-steps: shipping 3,119 → payment 2,438.
No row has a later step larger than an earlier one. 2,271 sessions contain timestamp ties. 32 purchasing sessions lack `session_start`.

**Checkout:** completion 52.3% (abandonment 47.7%); approximate median checkout → purchase time is 200 s.
The 'All' row equals the sum of the device rows (5,416).

**Retention** (257,314 observed first_visit users). Eligible users: D1 = all whose day 1 ≤ 2021-01-31; D7 = 238,649;
D30 = 170,413 (both match the Phase 2 complete-window counts).
| | D1 | D7 | D30 |
|---|---:|---:|---:|
| Retention rate | 4.40% | 0.67% | 0.13% |

All checkout, conversion and retention rates are within 0–100%.

## Findings that affect Phase 4
- **2,014 sessions have a purchase event that was not reached sequentially** (vs 2,834 sequential). Many purchases have no
  view_item → cart → checkout path in the same session. A user-level or cross-session journey view is needed to explain them.
- KPI-transaction purchase sessions (2,546) are fewer than KPI transactions (4,436). The rest of the KPI transactions
  occur in sessions that did not complete the sequence.
- Exact-day retention is very low. Phase 4 should also compare a range-based definition (e.g. active in days 1–7)
  and note the device/browser identity limit.

## BigQuery usage
| Item | Phase 3 | Cumulative |
|---|---:|---:|
| Query processing | 0.371 GiB (view creation 0 GiB) | ≈9.6 GiB of 1 TiB/month |
| Storage | 0 GiB (views only) | 1.352 GiB of 10 GiB lifetime |
