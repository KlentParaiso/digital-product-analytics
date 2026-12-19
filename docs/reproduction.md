# Architecture and reproduction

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
counts. Retention windows account for left- and right-censoring. Details: [data_model.md](data_model.md).

**Technology:** BigQuery Sandbox (GoogleSQL, no billing) · Python 3 (pandas, matplotlib, google-cloud-bigquery) ·
Power BI Desktop (PBIP: TMDL + PBIR) · Git/GitHub. The total cost was zero: about 11.6 GiB of the 1 TiB monthly query
allowance and 1.35 GiB of storage.

## Repository layout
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
Dashboard testing steps: [dashboard/README.md](../dashboard/README.md).
