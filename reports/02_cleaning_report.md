# Phase 2 — Cleaning and transformation report

**Status:** Complete. Four tables built in `{{PROJECT_ID}}.ga4_analytics`. All 31 reconciliation checks pass.
Outputs: `reports/query_outputs/05_validation.csv`, `06_distributions.csv`. Rules: `docs/cleaning_and_kpis.md`.

## Before → after
| Metric | Phase 1 (raw) | Phase 2 (clean) |
|---|---:|---:|
| Events | 4,295,584 | 4,295,584 (none removed) |
| Users | 270,154 | 270,154 |
| Sessions | 360,129 keys | 360,129 rows (5,272 without session_start kept; 845 cross-midnight kept whole) |
| Purchase events | 5,692 | 5,692 retained for behaviour |
| Transactions | 4,451 distinct valid IDs | 4,451 unique rows; **4,436 KPI-eligible** |
| Revenue, all purchase events | $362,165 | — |
| Revenue, valid-ID events | $330,348 | — |
| Revenue, deduplicated | $308,200 (Phase 1 used the max per ID) | $307,640 (canonical earliest record) |
| **Primary KPI revenue** | — | **$306,678** |

**Purchase accounting:** 5,692 = 906 invalid-ID events + 4,451 canonical transactions + 335 duplicate events.
**Revenue bridge:** $362,165 − $31,817 (invalid IDs) = $330,348 − $22,708 (duplicates) = $307,640 − $962 (15 excluded) = $306,678.

## Validation
- Row preservation: `events_clean` = 4,295,584. The sum of session events equals that. The sum of user sessions = 360,129. User purchase events = 5,692.
- Uniqueness: sessions, transactions and users each have rows = distinct keys. No NULL session keys.
- No row multiplication: every count above matches the Phase 1 baseline exactly.
- Revenue: KPI + excluded = deduplicated ($306,678 + $962 = $307,640).

## Findings from cleaning
- **450 anomalous purchases fully overlap.** All 450 have zero USD revenue, a local-revenue mismatch, no purchase
  params and a placeholder transaction ID. They are excluded from transaction KPIs and kept as behaviour events.
  The remaining invalid-ID events are 433 placeholder ($30,489) and 23 NULL ($1,328), with normal revenue.
- **Excluded transactions:** the 15 cross-user ID collisions are the same 15 IDs with conflicting revenue ($962).
- **Zero/missing revenue among KPI transactions:** 0 / 0.
- **Item vs order revenue:** 830 of 4,436 KPI transactions (18.7%, $81,494) differ by more than $0.01. They are flagged but not excluded.
- **Engagement:** 320,096 sessions (88.9%) are engaged. This is high and may reflect obfuscation, so treat it with caution.
- **Session channel:** 101,812 sessions (28.3%) have no source/medium params (`Unknown`).
  The others are Organic 100,994, Referral 84,909, Direct 37,839, Other (obfuscated) 25,364, Paid Search 7,684, Affiliates 1,330 and Email 197.
- **Acquisition channel (users):** Organic 101,742, Direct 64,109, Other (obfuscated) 47,101, Referral 40,020,
  Paid Search 14,282, Unknown 2,900. **42,263 users (15.6%) have more than one `traffic_source` value**, which is inconsistent
  with first-user semantics. The first event's value is used.
- **Cohorts:** 256,768 observed; 147 with multiple first_visit; 399 with events before first_visit; 12,840 with no
  first_visit (no cohort). Users without first_visit hold $65,209 (21.3%) of KPI revenue, so cohort-based revenue
  analysis covers about 79% of revenue. D7 window complete for 238,649 users; D30 for 170,413.

## BigQuery usage
| Item | Phase 2 |
|---|---:|
| Query processing (01–06) | ≈5.14 GiB (events 2.750, sessions 1.008, transactions 0.386, users 0.625, checks 0.366) |
| Cumulative (Phases 1–2) | ≈9.2 GiB of 1 TiB/month |
| Storage | 1.352 GiB (events_clean 1.196, sessions 0.097, users 0.058, transactions 0.001) of 10 GiB |

## Unresolved limitations
- Tables expire 60 days after creation (Sandbox). Rebuild from SQL is required, and repeated rebuilds consume
  the 10 GiB lifetime storage quota (about 1.35 GiB per rebuild).
- Unknown session traffic (28.3%) and inconsistent user-level `traffic_source` limit attribution.
- Item/order revenue mismatches and high engaged-session share reflect documented obfuscation. Absolute values are illustrative.
- `user_pseudo_id` is per device/browser, so cross-device users inflate user counts and deflate retention.
- No item-level table was built. Product analysis would need one in Phase 3 if in scope.
