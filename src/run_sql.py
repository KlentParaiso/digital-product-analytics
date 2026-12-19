"""Dry-run (default) or execute SQL files in BigQuery Sandbox and save aggregate results as CSV.

Usage:
    python src/run_sql.py sql/profiling/03_*.sql ...            # dry run: estimated bytes only
    python src/run_sql.py --execute sql/profiling/03_*.sql ...  # run and save to reports/query_outputs/
Project: GCP_PROJECT_ID (environment or .env) replaces {{PROJECT_ID}} in the SQL.
"""
import argparse
import glob
import os
import pathlib

from google.cloud import bigquery

ROOT = pathlib.Path(__file__).resolve().parents[1]
PLACEHOLDER = "{{PROJECT_ID}}"  # SQL files reference project-owned datasets through this placeholder


def project_id() -> str:
    """GCP_PROJECT_ID from the environment, else from the git-ignored .env file (see .env.example)."""
    pid = os.environ.get("GCP_PROJECT_ID", "")
    env = ROOT / ".env"
    if not pid and env.exists():
        for line in env.read_text(encoding="utf-8").splitlines():
            key, _, value = line.partition("=")
            if key.strip() == "GCP_PROJECT_ID":
                pid = value.strip()
    if not pid:
        raise SystemExit("Set GCP_PROJECT_ID in the environment or in .env (copy .env.example).")
    return pid
MAX_BYTES_BILLED = 20 * 1024**3  # hard per-query cap; the job fails instead of exceeding it
OUT_DIR = ROOT / "reports" / "query_outputs"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("patterns", nargs="+")
    ap.add_argument("--execute", action="store_true")
    ap.add_argument("--out-dir", type=pathlib.Path, default=OUT_DIR)
    args = ap.parse_args()
    files = sorted({pathlib.Path(f) for p in args.patterns for f in glob.glob(p)})

    # Application Default Credentials (gcloud auth application-default login); stored in the user profile.
    project = project_id()
    client = bigquery.Client(project=project)

    for f in files:
        sql = f.read_text(encoding="utf-8").replace(PLACEHOLDER, project)
        dry = client.query(sql, job_config=bigquery.QueryJobConfig(dry_run=True, use_query_cache=False))
        print(f"{f.name}: {dry.total_bytes_processed / 1024**3:.3f} GiB estimated")
        if not args.execute:
            continue
        job = client.query(sql, job_config=bigquery.QueryJobConfig(maximum_bytes_billed=MAX_BYTES_BILLED))
        result = job.result()
        if job.statement_type != "SELECT":  # DDL (CREATE SCHEMA / CREATE TABLE AS SELECT): nothing to export
            print(f"  {job.statement_type}: billed {(job.total_bytes_billed or 0) / 1024**3:.3f} GiB")
            continue
        df = result.to_dataframe()
        if "user_pseudo_id" in df.columns:
            raise SystemExit(f"{f.name}: user-level output refused; outputs must be aggregated.")
        args.out_dir.mkdir(parents=True, exist_ok=True)
        df.to_csv(args.out_dir / f"{f.stem}.csv", index=False)
        print(f"  billed {(job.total_bytes_billed or 0) / 1024**3:.3f} GiB, {len(df)} rows -> {f.stem}.csv")


if __name__ == "__main__":
    main()
