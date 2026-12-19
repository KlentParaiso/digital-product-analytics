"""Validate the generated PBIP without Power BI Desktop.

1. PBIR/PBIP JSON files against Microsoft's published JSON schemas (cached outside the repo).
2. Model integrity: DAX and visual field references exist; relationship columns exist; navigation targets exist.
3. KPI reconciliation: measure formulas replicated in pandas on the same CSVs vs validated SQL results.
Usage: .venv\\Scripts\\python.exe dashboard\\validate_pbip.py
"""
import json
import os
import pathlib
import re
import sys
import urllib.request

import pandas as pd
from jsonschema import Draft7Validator
from referencing import Registry, Resource

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import build_pbip as b  # noqa: E402

CACHE = pathlib.Path(os.environ.get("LOCALAPPDATA", ".")) / "pbir_schema_cache"
CACHE.mkdir(exist_ok=True)
fails = []


def check(name, ok, detail=""):
    print(f"[{'pass' if ok else 'FAIL'}] {name}{(' - ' + detail) if detail and not ok else ''}")
    if not ok:
        fails.append(name)


def retrieve(uri):
    f = CACHE / re.sub(r"[^A-Za-z0-9.]+", "_", uri)
    if not f.exists():
        f.write_bytes(urllib.request.urlopen(urllib.request.Request(uri, headers={"User-Agent": "pbip-validate"})).read())
    return Resource.from_contents(json.loads(f.read_text(encoding="utf-8")))


# 1. JSON schema validation
registry = Registry(retrieve=retrieve)
files = [b.DASH / f"{b.NAME}.pbip", b.SM / "definition.pbism", *b.RP.rglob("*.json"), b.RP / "definition.pbir"]
files = [f for f in files if "StaticResources" not in f.parts]
schema_errors = []
for f in files:
    doc = json.loads(f.read_text(encoding="utf-8"))
    schema = registry.get_or_retrieve(doc["$schema"]).value.contents
    errs = list(Draft7Validator(schema, registry=registry).iter_errors(doc))
    schema_errors += [f"{f.relative_to(b.DASH)}: {e.json_path}: {e.message[:160]}" for e in errs[:3]]
check(f"{len(files)} PBIR/PBIP files valid against published schemas", not schema_errors, "\n  " + "\n  ".join(schema_errors[:15]))

# 2. Model integrity
tables = {}
for t in (b.SM / "definition/tables").glob("*.tmdl"):
    txt = t.read_text(encoding="utf-8")
    tables[t.stem] = set(re.findall(r"^\tcolumn '?([^'\n]+?)'?$", txt, re.M))
measures = b.MEASURE_NAMES
check("no reserved table name 'Measures'; measure table '_Measures' present",
      "measures" not in {t.lower() for t in tables} and b.MT in tables, str(sorted(tables)))
bad = []
for _, name, dax, _ in b.MEASURES:
    for tbl, col in re.findall(r"([A-Za-z_][A-Za-z0-9_]*)\[([^\]]+)\]", dax):
        if col not in tables.get(tbl, set()):
            bad.append(f"{name}: {tbl}[{col}]")
    for ref in re.findall(r"(?<![A-Za-z0-9_\]])\[([^\]]+)\]", dax):
        if ref not in measures:
            bad.append(f"{name}: [{ref}]")
check("DAX column and measure references resolve", not bad, "; ".join(bad))
bad = [f"{a}->{c}" for a, c in b.RELATIONSHIPS for x in (a, c) if x.split(".")[1] not in tables.get(x.split(".")[0], set())]
check("relationship columns exist", not bad, "; ".join(bad))
bad, nav = [], set()
page_names = {p for p, _ in b.PAGES}
for f in b.RP.rglob("visual.json"):
    s = f.read_text(encoding="utf-8")
    for kind, ent, prop in re.findall(r'"(Column|Measure)": \{\s*"Expression": \{\s*"SourceRef": \{\s*"Entity": "([^"]+)"\s*\}\s*\},\s*"Property": "([^"]+)"', s):
        if (kind == "Measure" and (ent != b.MT or prop not in measures)) or (kind == "Column" and prop not in tables.get(ent, set())):
            bad.append(f"{f.parent.name}: {ent}.{prop}")
    nav |= set(re.findall(r"\"navigationSection\": \{\s*\"expr\": \{\s*\"Literal\": \{\s*\"Value\": \"'([^']+)'\"", s))
check("visual field references resolve", not bad, "; ".join(sorted(set(bad))))
check("navigation buttons target existing pages", nav == page_names, str(nav ^ page_names))
for p in (b.RP / "definition/pages").iterdir():
    if p.is_dir():
        boxes = [json.loads(v.read_text(encoding="utf-8"))["position"] for v in p.rglob("visual.json")]
        out = [x for x in boxes if x["x"] + x["width"] > 1280 or x["y"] + x["height"] > 720]
        check(f"{p.name}: all visuals inside 1280x720 canvas", not out)

# 2b. Targeted rendering checks (Desktop-reported clipping, invisible nav labels, missing heatmap, table scroll)
vis = {f: json.loads(f.read_text(encoding="utf-8"))["visual"] for f in b.RP.rglob("visual.json")}
bad_btn, bad_pad, bad_tbl, bad_fill, heat, tk = [], [], [], [], 0, 0
for f, v in vis.items():
    o, c, t = v.get("objects", {}), v["visualContainerObjects"], v["visualType"]
    if t == "actionButton":
        for k in ("icon", "text", "fill", "outline"):
            if not any("show" in e["properties"] and "selector" not in e for e in o[k]) or \
                    any("show" in e["properties"] and "selector" in e for e in o[k]):
                bad_btn.append(f"{f.parent.name}.{k}")
        if not any("text" in e["properties"] for e in o["text"]):
            bad_btn.append(f"{f.parent.name}.label")
    if t in ("textbox", "shape", "actionButton") and c["background"][0]["properties"]["show"] == b.L(False):
        if c.get("padding") != b.NOPAD:
            bad_pad.append(f.parent.name)
    if t == "tableEx" and len(o.get("columnWidth", [])) != len(v["query"]["queryState"]["Values"]["projections"]):
        bad_tbl.append(f.parent.name)
    s = json.dumps(o)
    if "linearGradient2" in s:
        heat += 1
        g = o["values"][1]["properties"]["backColor"]["solid"]["color"]["expr"]["FillRule"]["FillRule"]["linearGradient2"]
        if any("expr" in g[k][list(g[k])[0]] for k in g):
            bad_fill.append(f.parent.name)
    tk += "not affected by filters" in s
check("buttons: 'show' toggles without selector, styling with selector, label text set", not bad_btn, str(bad_btn))
check("unpanelled textboxes/shapes/buttons have zero padding", not bad_pad, str(bad_pad))
check("tables: explicit width for every column", not bad_tbl, str(bad_tbl))
check("cohort heatmap present; gradient colours are bare literals", heat == 1 and not bad_fill, f"{heat} {bad_fill}")
check("fixed-period takeaways labelled on every page", tk == len(b.PAGES), str(tk))

df = (b.SM / "definition/expressions.tmdl").read_text(encoding="utf-8")
print(f"[info] DataFolder: {'placeholder (publication build)' if b.PLACEHOLDER_FOLDER in df else 'local path (rebuild without --local before committing)'}")

# 3. KPI reconciliation (pandas replicas of DAX measures, no filters) vs validated SQL results
D = lambda n: pd.read_csv(b.DATA / f"{n}.csv")
sd, rv, fd, kp, cc, jr, ad, rs, rc, rp = (D(n) for n in (
    "rpt_session_daily", "rpt_revenue_daily", "rpt_funnel_daily", "rpt_kpi_summary", "checkout_completion",
    "journey_7d", "rpt_acquisition_daily", "retention_segments", "rpt_retention_cohort", "repeat_purchase"))
allk = kp[kp.period == "All"].iloc[0]
cca = cc[cc.seg == "All"].iloc[0]
ja = jr[jr.seg == "All"].iloc[0]
rsa = lambda w: rs[(rs.dim == "All") & (rs.window == w)].iloc[0]
EXPECTED = {  # validated values from reports 02-04
    "Sessions": (sd.sessions.sum(), 360129), "Revenue (USD)": (round(rv.kpi_revenue_usd.sum()), 306678),
    "Eligible Transactions": (rv.kpi_transactions.sum(), 4436), "AOV (USD)": (round(rv.kpi_revenue_usd.sum() / rv.kpi_transactions.sum(), 2), 69.13),
    "Session Conversion Rate %": (round(100 * sd.sessions_with_kpi_transaction.sum() / sd.sessions.sum(), 2), 1.12),
    "Purchase Events (behavioural)": (sd.purchase_events.sum(), 5692), "Excluded Transactions": (rv.excluded_transactions.sum(), 15),
    "Users (fixed period)": (allk.users, 270154), "Purchasers (fixed period)": (allk.purchasers, 3692),
    "Funnel view/cart/checkout/purchase": (tuple(fd[["s1_view_item", "s2_add_to_cart", "s3_begin_checkout", "s4_purchase"]].sum()),
                                           (77020, 15167, 5416, 2834)),
    "Strict purchase sessions with eligible txn": (fd.s4_purchase_kpi.sum(), 2546),
    "Strict / all-checkout completion %": ((round(100 * cca.strict_completed_sessions / cca.strict_checkout_sessions, 1),
                                            round(100 * cca.all_completed_sessions / cca.all_checkout_sessions, 1)), (52.3, 43.6)),
    "7-day purchase rate % / cross-session share %": ((round(100 * ja.purchase_7d / ja.eligible_users, 2),
                                                       round(100 * ja.purchase_cross_session / ja.purchase_7d, 1)), (3.76, 37.2)),
    "Users First Seen (acquisition)": (ad.users.sum(), 270154), "Acquisition revenue": (round(ad.kpi_revenue_usd.sum()), 306678),
    "Retention D1 / D7 / D30 exact, D1-7 / D1-30 range %": (tuple(round(100 * rsa(w).retained / rsa(w).eligible, 2)
                                                                  for w in b.WINDOWS.values()), (4.40, 0.67, 0.13, 7.86, 10.58)),
    "Acquisition buyer rate range excl. Unknown %": ((lambda g: (round(100 * (g.purchasers / g.users).min(), 2),
                                                                 round(100 * (g.purchasers / g.users).max(), 2)))(
        ad[ad.acquisition_channel != "Unknown"].groupby("acquisition_channel")[["purchasers", "users"]].sum()), (1.23, 1.50)),
    "Retention cohort eligible D7 / D30": ((rc[rc.day_n == 7].eligible_users.sum(), rc[rc.day_n == 30].eligible_users.sum()), (238649, 170413)),
    "Repeat purchaser share %": (round(100 * (rp.purchasers_2_tx[0] + rp.purchasers_3plus_tx[0]) / rp.purchasers[0], 2), 11.81),
}
for k, (actual, exp) in EXPECTED.items():
    actual = tuple(float(x) for x in actual) if isinstance(actual, tuple) else float(actual)
    exp = tuple(float(x) for x in exp) if isinstance(exp, tuple) else float(exp)
    check(f"KPI {k} = {exp}", actual == exp, f"got {actual}")
m = pd.read_csv(b.DATA / "retention_cohort_matrix.csv")
check("incomplete retention windows have eligible = 0 (rendered blank, not 0%)",
      bool(((m.eligible == 0) <= (m.retained == 0)).all()) and int((m.eligible == 0).sum()) > 0)
for f in b.DATA.glob("*.csv"):
    if re.search(r"user_pseudo_id|session_key", pd.read_csv(f, nrows=0).columns.str.cat(sep=",")):
        check(f"no identifiers in {f.name}", False)
print(f"\n{'ALL CHECKS PASSED' if not fails else f'{len(fails)} FAILED'}")
sys.exit(1 if fails else 0)
