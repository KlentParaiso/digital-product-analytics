# Validation and testing

Automated checks (executed by scripts or SQL) and manual checks (performed by the author) are recorded separately.
A check counts as passed only if it was actually run. Anything not run is listed as not run.

## Automated validation (executed)
| Phase | Check | Result | Source |
|---|---|---|---|
| 1 Profiling | Baseline reproduced in BigQuery: 4,295,584 events, 270,154 users, 360,129 sessions, 92 shards; schema verified from metadata | Verified | [01_profiling_report.md](01_profiling_report.md) |
| 2 Cleaning | `sql/transform/05_validation.sql`: reconciliation of cleaned tables with the raw source | 31 / 31 pass | [02_cleaning_report.md](02_cleaning_report.md) |
| 3 Modelling | `sql/models/11_validation.sql`: view grain uniqueness and reconciliation with Phase 2 totals | 38 / 38 pass, plus 18 informational values | [03_modeling_report.md](03_modeling_report.md) |
| 4 EDA | `src/eda_analysis.py`: totals reconcile (sessions, transactions, revenue, users), funnels non-increasing, retention eligibility | 11 / 11 pass | [04_eda_findings.md](04_eda_findings.md) |
| 5 Dashboard | `dashboard/validate_pbip.py`: 109 PBIR/PBIP files against Microsoft's published schemas; DAX, visual, relationship and navigation references; canvas bounds; button, padding, table-width and heatmap structure; 19 KPI groups reconciled with pandas replicas of the measures; no identifier columns | All checks pass (last run after the final correction round) | [dashboard/README.md](../dashboard/README.md) |
| 6 Repository | Markdown links and anchors resolve in the publishable file set; no credentials, project IDs, absolute paths, personal e-mail or identifier columns in files Git would publish; `.gitignore` excludes secrets, `.env`, `.venv`, caches, Power BI local files, `CLAUDE.md` and derived data (pending dataset terms) | Pass (2026-12-19) | This file |

**Not run:** `dashboard/validate_tmdl.ps1` (the optional Microsoft TMDL deserializer check). It was blocked by the
automated session's permission policy and has not been run manually.

## Manual testing in Power BI Desktop (author)
| Test | Result | Notes |
|---|---|---|
| Open `DigitalProductAnalytics.pbip` | Pass | Reported after the reserved-name fix (`Measures` → `_Measures`) |
| Refresh from `data/powerbi/` CSVs | Pass | Reported by the author |
| Corrected dashboard renders in Desktop | Pass | Reported by the author after the final correction round (individual elements not itemised) |
| KPI values with no filters match the [expected values](../dashboard/README.md#open-and-test-in-power-bi-desktop) | Not recorded | |
| Sidebar navigation | Pass | Reported by the author |
| Mobile device filtering | Pass | Reported by the author |
| Fixed-period insights remain unchanged when filtering | Pass | Reported by the author |
| Clear filters restores baseline KPIs | Pass | Reported by the author |
| Retention heatmap row `2021-01-25`: D1 exact 4.1%, other windows blank | Not recorded | |

Results marked *Not recorded* have not been reported to the documentation. Update them only after performing the test.
