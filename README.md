# Digital Product Analytics & User Conversion Intelligence

End-to-end product analytics on 4.3 million real (obfuscated) GA4 e-commerce events: BigQuery modelling, Python EDA and a
four-page Power BI dashboard. The aim is to find where an online store loses buyers and what to fix first across
**engagement, purchase conversion, checkout and retention**.

**[Business case study](reports/case_study.md)** · **[Dashboard guide](dashboard/README.md)** ·
**[Validation and testing](reports/validation_and_testing.md)** · **[Data source and permissions](docs/data_source.md)**

## Business objective
1. Where in the journey (product view → cart → checkout → purchase) is the largest loss, and does it differ by device?
2. Does session-level reporting misstate conversion or channel performance?
3. How well are new users retained, and how valuable are repeat buyers?
4. Which actions should come first, and which KPIs should track them?

## Headline KPIs
Source: Google Merchandise Store GA4 export, 2020-11-01 to 2021-01-31. All values were executed in BigQuery and reconciled
across phases (see [validation](reports/validation_and_testing.md)).

| KPI | Value | KPI | Value |
|---|---:|---|---:|
| Events | 4,295,584 | Eligible transactions | 4,436 |
| Users (device/browser) | 270,154 | Revenue (eligible transactions) | $306,678 |
| Sessions | 360,129 | Average order value | $69.13 |
| Session conversion | 1.12% | User conversion | 1.37% |
| Product view → add to cart (sessions) | 19.7% | Strict checkout completion | 52.3% |
| 7-day user purchase rate (ordered journey) | 3.76% | Buyers who finish in a later session | 37.2% |
| Retention D1 exact day / D1–7 any day | 4.40% / 7.86% | Repeat purchasers (share of revenue) | 11.8% (24.7%) |

Definitions: [docs/cleaning_and_kpis.md](docs/cleaning_and_kpis.md#kpi-definitions). Financial KPIs count only
*eligible* transactions: valid, de-duplicated IDs, without cross-user or revenue conflicts.

## Key findings
1. **Product view → cart is the largest loss.** Only 19.7% of 77,020 product-view sessions add to cart, almost identically on
   desktop and mobile.
2. **Session funnels understate conversion.** 37.2% of 7-day buyers complete their purchase in a later session.
3. **Checkout loses most sessions before shipping.** 57.6% of checkout sessions reach the shipping step. Purchases (52.3%)
   exceed payment-step sessions (45.0%), which points to tracking gaps.
4. **Attribution is distorted.** 59.9% of Referral session revenue ($99,900) comes from the store's own domains.
   "Unknown" covers 28.3% of sessions. First-user acquisition rates are similar across channels (1.23–1.50%).
5. **Revenue is holiday-driven.** December produced 51.5% of revenue. January session conversion halved (1.52% → 0.71%), and
   AOV fell from $74.00 to $63.51 between November and January.
6. **Early retention is weak.** Exact D7 is 0.67% but range D1–7 is 7.86%, so exact-day metrics understate return. Late-December
   cohorts retain worst.
7. **Repeat buyers are few but valuable.** 11.8% of buyers produce 24.7% of revenue, but 57% of second orders come within 24 h,
   which suggests split orders rather than loyalty.

## Recommendations (prioritised)
1. **Fix measurement:** add referral exclusions, enforce UTM tagging and audit checkout event coverage before reallocating
   channel budgets.
2. **Raise product page → cart conversion:** A/B test price/shipping visibility and add-to-cart prominence.
3. **Reduce pre-shipping abandonment:** show shipping costs earlier and send 7-day abandoned-checkout reminders.
4. **Report the 7-day user funnel** alongside the session funnel as a primary conversion KPI.
5. **Run a first-week (D1–7) lifecycle programme** and a post-holiday demand plan.
6. **Build a repeat-purchase programme** once split orders are separated from genuine repeats.

Evidence, limitations and success metrics: [reports/case_study.md](reports/case_study.md).

## Dashboard
A Power BI Project (`dashboard/DigitalProductAnalytics.pbip`) with four pages: Executive Overview, Conversion & Checkout,
Acquisition & Engagement, and Retention & Customer Behavior. It has date, device and channel slicers and sidebar navigation.
Panels marked *fixed period* do not respond to filters.

Dashboard screenshots and the Python EDA charts (`reports/figures/`) are not published, because the dataset's terms do
not explicitly allow redistributing derived data (see [data rights](#license-and-data-rights)). Rebuild them locally
with the steps below. Page contents: [dashboard/README.md](dashboard/README.md#pages).

## Architecture
```text
bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*   (92 daily shards, raw data never leaves BigQuery)
   │ sql/transform   CTAS tables: events_clean · sessions · transactions · users
   ▼ sql/models      views: dim_date, mdl_* (internal), rpt_* (reporting layer)
   │ sql/eda, sql/export  ──► src/run_sql.py: dry-run first, 20 GiB per-query cap, refuses user-level output
   ▼
reports/query_outputs/*.csv · data/powerbi/*.csv   (aggregates only; kept local, git-ignored)
   │ src/eda_analysis.py ──► reports/figures/*.png, eda_rates.csv
   └ dashboard/build_pbip.py ──► Power BI Project (TMDL model + PBIR report) ──► dashboard/validate_pbip.py
```
The model separates units (events, users, sessions, transactions) and uses ordered funnels rather than independent event
counts. Retention windows account for left- and right-censoring. Details: [docs/data_model.md](docs/data_model.md).

## Technology
BigQuery Sandbox (GoogleSQL, no billing) · Python 3 (pandas, matplotlib, google-cloud-bigquery) · Power BI Desktop (PBIP:
TMDL + PBIR) · Git/GitHub. The total cost was zero: about 11.6 GiB of the 1 TiB monthly query allowance and 1.35 GiB of storage.

## Repository
```text
sql/profiling/  Phase 1 profiling (schema, quality, transactions)     docs/        data source, KPIs, data model
sql/transform/  Phase 2 cleaned tables + validation                    reports/     phase reports, case study, validation
sql/models/     Phase 3 views + validation                             dashboard/   PBIP, theme, generator, validators
sql/eda/        Phase 4 aggregate analyses                             .env.example project ID template
sql/export/     reporting views (Power BI inputs)                      src/         run_sql.py (BigQuery runner), eda_analysis.py
```
Generated locally and git-ignored: `reports/query_outputs/`, `data/powerbi/`, `reports/figures/`, `docs/images/`.

## Reproduce
Requirements: a Google account, the BigQuery Sandbox (no billing), Python 3.10+, and Power BI Desktop (Windows).
```powershell
# 1. Authenticate with Application Default Credentials (no service-account keys)
winget install --id Google.CloudSDK -e
gcloud auth application-default login
gcloud auth application-default set-quota-project YOUR_PROJECT_ID

# 2. Project ID: SQL uses the {{PROJECT_ID}} placeholder; run_sql.py fills it from GCP_PROJECT_ID
Copy-Item .env.example .env        # then edit .env (git-ignored): GCP_PROJECT_ID=your-project-id

# 3. Environment
python -m venv .venv; .\.venv\Scripts\Activate.ps1; pip install -r requirements.txt

# 4. BigQuery: each command dry-runs first; add --execute to run
python src/run_sql.py --execute "sql/transform/0[0-6]_*.sql"    # tables (expire after 60 days in Sandbox)
python src/run_sql.py --execute "sql/models/*.sql"              # views + validation
python src/run_sql.py --execute "sql/eda/*.sql"                 # -> reports/query_outputs/
python src/run_sql.py --execute --out-dir data/powerbi "sql/export/*.sql"

# 5. Python EDA and Power BI Project
python src/eda_analysis.py
python dashboard/build_pbip.py --local; python dashboard/validate_pbip.py
```
Open `dashboard/DigitalProductAnalytics.pbip` in Power BI Desktop and click **Refresh**. `--local` writes this machine's
`data/powerbi/` path into the `DataFolder` parameter. The committed model holds a placeholder path, so rebuild without
`--local` before committing. To run SQL in the BigQuery console instead, replace `{{PROJECT_ID}}` with your project ID.

## Data, privacy and limitations
- Raw events and user- or session-level rows stay in BigQuery, and the runner refuses to export `user_pseudo_id`.
  The repository holds SQL, code and documentation; aggregated outputs stay local. No credentials or project IDs are stored here.
- The data is Google's **obfuscated** sample. Absolute values are illustrative, and internal consistency is limited.
  `user_pseudo_id` identifies a device or browser, not a person. Three holiday-heavy months cannot separate seasonality from trend.
- Results are associations, not causal effects. Full list: [docs/data_source.md](docs/data_source.md#limitations).

## AI-assisted development
Built with Claude Code (Anthropic) under the author's direction. The AI drafted the SQL, Python, Power BI generator and
documentation. The author:
- ran every BigQuery query;
- tested the dashboard in Power BI Desktop;
- reviewed the output.

Every reported number comes from executed queries or from scripts run on their outputs. Automated and manual checks are
recorded separately in [reports/validation_and_testing.md](reports/validation_and_testing.md).

## License and data rights
The original code and documentation are licensed under the [MIT License](LICENSE). The licence does **not** cover the
source dataset or data derived from it. No official page we could read states terms for redistributing
`ga4_obfuscated_sample_ecommerce`, so derived files (CSVs, charts, screenshots) are not published. The documentation
quotes summary statistics from the analysis, with attribution to Google's public dataset. Sources and decision:
[publication permissions](docs/data_source.md#publication-permissions). Google, Google Analytics and Power BI are
trademarks of their respective owners.
