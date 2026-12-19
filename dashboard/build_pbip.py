"""Generate the Power BI Project (PBIP: TMDL semantic model + PBIR report) from aggregate CSVs.

Usage: .venv\\Scripts\\python.exe dashboard\\build_pbip.py
Inputs: data/powerbi/*.csv (Phase 4 exports) and reports/query_outputs/0[3467]_*.csv (EDA aggregates).
All inputs are aggregates without identifiers. Output is deterministic (stable lineage tags).
"""
import json
import pathlib
import re
import shutil
import uuid

import pandas as pd

ROOT = pathlib.Path(__file__).resolve().parents[1]
DATA, QO, DASH = ROOT / "data/powerbi", ROOT / "reports/query_outputs", ROOT / "dashboard"
NAME = "DigitalProductAnalytics"
SM, RP = DASH / f"{NAME}.SemanticModel", DASH / f"{NAME}.Report"
NS = uuid.UUID("6f1d2c4e-1a2b-4c3d-8e9f-0a1b2c3d4e5f")
tag = lambda s: str(uuid.uuid5(NS, s))

NAVY, NAVY2, CANVAS, BLUE, TEAL = "#142438", "#1E3A5F", "#F1F5F9", "#2563EB", "#0D9488"
INK, INK2, MUTED, LINE = "#0F172A", "#475569", "#94A3B8", "#E2E8F0"
# Committed model carries a placeholder path; "--local" writes this machine's path (do not commit that build)
PLACEHOLDER_FOLDER = "C:\\path\\to\\digital-product-analytics\\data\\powerbi\\"
LOCAL = "--local" in __import__("sys").argv
MT = "_Measures"  # measure home table ("Measures" is reserved by Power BI Desktop)
SCHEMA = "https://developer.microsoft.com/json-schemas/fabric"
V_REPORT, V_PAGE, V_VC = "3.3.0", "2.1.0", "2.13.0"
# exact-day and range retention are different metrics: the label carries the type everywhere it is shown
WINDOWS = {"D1": "D1 exact", "D7": "D7 exact", "D30": "D30 exact", "D1-7": "D1-7 range", "D1-30": "D1-30 range"}


# ---------------------------------------------------------------- 1. compact aggregate datasets
def prepare_data():
    chk = pd.read_csv(QO / "03_checkout_completion.csv")
    summ = pd.read_csv(DATA / "rpt_checkout_summary.csv")[["device_category", "median_sec_checkout_to_purchase",
                                                           "p90_sec_checkout_to_purchase"]]
    chk.merge(summ, left_on="seg", right_on="device_category", how="left").drop(columns="device_category") \
        .to_csv(DATA / "checkout_completion.csv", index=False)
    shutil.copyfile(QO / "04_journeys_7d.csv", DATA / "journey_7d.csv")
    shutil.copyfile(QO / "07_repeat_purchase.csv", DATA / "repeat_purchase.csv")
    ret = pd.read_csv(QO / "06_retention_segments.csv")
    windows = [(WINDOWS[c], o, e, r) for c, o, e, r in (
        ("D1", 1, "elig_d1", "ret_d1"), ("D7", 2, "elig_d7", "ret_d7"), ("D30", 3, "elig_d30", "ret_d30"),
        ("D1-7", 4, "elig_d7", "ret_d1_7"), ("D1-30", 5, "elig_d30", "ret_d1_30"))]
    long = pd.concat([ret[["dim", "seg", "cohort_users"]].assign(window=w, window_order=o, eligible=ret[e], retained=ret[r])
                      for w, o, e, r in windows], ignore_index=True)
    m = long[long.dim == "cohort_week"].copy()
    m["cohort_week_label"] = m.seg.where(m.seg != "2020-10-26", "2020-10-26 (1 Nov only)")
    m.drop(columns=["dim", "seg"]).to_csv(DATA / "retention_cohort_matrix.csv", index=False)
    long[long.dim != "cohort_week"].to_csv(DATA / "retention_segments.csv", index=False)


# ---------------------------------------------------------------- 2. semantic model (TMDL)
def q(name):  # TMDL object name quoting
    return name if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name) else "'" + name.replace("'", "''") + "'"


TYPES = {"int64": ("int64", "Int64.Type", "#,0"), "double": ("double", "type number", "#,0.00"),
         "boolean": ("boolean", "type logical", None), "dateTime": ("dateTime", "type date", "yyyy-mm-dd"),
         "string": ("string", "type text", None)}
VISIBLE = {"date", "month", "week_start", "weekday", "device_category", "session_channel", "acquisition_channel",
           "first_device_category", "period", "seg", "dim", "window", "cohort_week_label", "session_date",
           "transaction_date", "first_seen_date", "cohort_date"}


def col_type(s):
    if s.dtype == bool:
        return "boolean"
    if pd.api.types.is_integer_dtype(s):
        return "int64"
    if pd.api.types.is_float_dtype(s):
        return "double"
    if s.dropna().astype(str).str.fullmatch(r"\d{4}-\d{2}-\d{2}").all() and s.notna().any():
        return "dateTime"
    return "string"


def csv_table(name):
    df = pd.read_csv(DATA / f"{name}.csv")
    cols = [(c, col_type(df[c])) for c in df.columns]
    lines = [f"table {name}", f"\tlineageTag: {tag(name)}", ""]
    for c, t in cols:
        dt, _, fmt = TYPES[t]
        lines += [f"\tcolumn {q(c)}", f"\t\tdataType: {dt}"]
        if fmt:
            lines.append(f"\t\tformatString: {fmt}")
        if c not in VISIBLE:
            lines.append("\t\tisHidden")
        lines += [f"\t\tlineageTag: {tag(name + '.' + c)}", "\t\tsummarizeBy: none", f"\t\tsourceColumn: {c}", ""]
    typed = ", ".join(f'{{"{c}", {TYPES[t][1]}}}' for c, t in cols)
    lines += [f"\tpartition {name} = m", "\t\tmode: import", "\t\tsource =", "\t\t\t\tlet",
              f'\t\t\t\t    Source = Csv.Document(File.Contents(DataFolder & "{name}.csv"), [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),',
              "\t\t\t\t    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),",
              f'\t\t\t\t    Typed = Table.TransformColumnTypes(Promoted, {{{typed}}}, "en-US")',
              "\t\t\t\tin", "\t\t\t\t    Typed", ""]
    return "\n".join(lines)


def static_table(name, cols, rows, sort_by=None):
    """cols: [(name, 'string'|'int64')]; sort_by: {col: sort_col}."""
    lines = [f"table {name}", f"\tlineageTag: {tag(name)}", ""]
    for c, t in cols:
        lines += [f"\tcolumn {q(c)}", f"\t\tdataType: {t}"]
        if c.endswith("_order"):
            lines.append("\t\tisHidden")
        lines += [f"\t\tlineageTag: {tag(name + '.' + c)}", "\t\tsummarizeBy: none", f"\t\tsourceColumn: {c}"]
        if sort_by and c in sort_by:
            lines.append(f"\t\tsortByColumn: {sort_by[c]}")
        lines.append("")
    mtype = ", ".join(f"{c} = {'text' if t == 'string' else 'Int64.Type'}" for c, t in cols)
    mrows = ", ".join("{" + ", ".join(f'"{v}"' if isinstance(v, str) else str(v) for v in r) + "}" for r in rows)
    lines += [f"\tpartition {name} = m", "\t\tmode: import", f"\t\tsource = #table(type table [{mtype}], {{{mrows}}})", ""]
    return "\n".join(lines)


PCT, INT, USD, USD2 = "0.0%", "#,0", r"\$#,0", r"\$#,0.00"
FIX_KPI = 'rpt_kpi_summary[period] = "All"'
MEASURES = [  # (display folder, name, DAX, format)
    ("1 Sessions & revenue", "Sessions", "SUM(rpt_session_daily[sessions])", INT),
    ("1 Sessions & revenue", "Engaged Session Rate", "DIVIDE(SUM(rpt_session_daily[engaged_sessions]), [Sessions])", PCT),
    ("1 Sessions & revenue", "Converting Sessions", "SUM(rpt_session_daily[sessions_with_kpi_transaction])", INT),
    ("1 Sessions & revenue", "Session Conversion Rate", "DIVIDE([Converting Sessions], [Sessions])", "0.00%"),
    ("1 Sessions & revenue", "Behavioural Purchase Sessions", "SUM(rpt_session_daily[sessions_with_purchase_event])", INT),
    ("1 Sessions & revenue", "Purchase Events (behavioural)", "SUM(rpt_session_daily[purchase_events])", INT),
    ("1 Sessions & revenue", "Eligible Transactions", "SUM(rpt_revenue_daily[kpi_transactions])", INT),
    ("1 Sessions & revenue", "Revenue (USD)", "SUM(rpt_revenue_daily[kpi_revenue_usd])", USD),
    ("1 Sessions & revenue", "AOV (USD)", "DIVIDE([Revenue (USD)], [Eligible Transactions])", USD2),
    ("1 Sessions & revenue", "Excluded Transactions", "SUM(rpt_revenue_daily[excluded_transactions])", INT),
    ("1 Sessions & revenue", "Excluded Revenue (USD)", "SUM(rpt_revenue_daily[excluded_revenue_usd])", USD),
    ("2 Fixed period", "Users (fixed period)", f"CALCULATE(SUM(rpt_kpi_summary[users]), {FIX_KPI})", INT),
    ("2 Fixed period", "Purchasers (fixed period)", f"CALCULATE(SUM(rpt_kpi_summary[purchasers]), {FIX_KPI})", INT),
    ("2 Fixed period", "User Conversion (fixed period)", "DIVIDE([Purchasers (fixed period)], [Users (fixed period)])", "0.00%"),
    ("2 Fixed period", "Period Sessions", "IF(HASONEVALUE(rpt_kpi_summary[period]), SUM(rpt_kpi_summary[sessions]))", INT),
    ("2 Fixed period", "Period Users", "IF(HASONEVALUE(rpt_kpi_summary[period]), SUM(rpt_kpi_summary[users]))", INT),
    ("2 Fixed period", "Period Purchasers", "IF(HASONEVALUE(rpt_kpi_summary[period]), SUM(rpt_kpi_summary[purchasers]))", INT),
    ("2 Fixed period", "Period Transactions", "IF(HASONEVALUE(rpt_kpi_summary[period]), SUM(rpt_kpi_summary[kpi_transactions]))", INT),
    ("2 Fixed period", "Period Revenue (USD)", "IF(HASONEVALUE(rpt_kpi_summary[period]), SUM(rpt_kpi_summary[kpi_revenue_usd]))", USD),
    ("2 Fixed period", "Period Session Conversion",
     "IF(HASONEVALUE(rpt_kpi_summary[period]), DIVIDE(SUM(rpt_kpi_summary[sessions_with_kpi_transaction]), SUM(rpt_kpi_summary[sessions])))", "0.00%"),
    ("2 Fixed period", "Period User Conversion",
     "IF(HASONEVALUE(rpt_kpi_summary[period]), DIVIDE(SUM(rpt_kpi_summary[purchasers]), SUM(rpt_kpi_summary[users])))", "0.00%"),
    ("3 Funnel", "View Item Sessions", "SUM(rpt_funnel_daily[s1_view_item])", INT),
    ("3 Funnel", "Add to Cart Sessions", "SUM(rpt_funnel_daily[s2_add_to_cart])", INT),
    ("3 Funnel", "Begin Checkout Sessions", "SUM(rpt_funnel_daily[s3_begin_checkout])", INT),
    ("3 Funnel", "Shipping Info Sessions", "SUM(rpt_funnel_daily[s3a_add_shipping_info])", INT),
    ("3 Funnel", "Payment Info Sessions", "SUM(rpt_funnel_daily[s3b_add_payment_info])", INT),
    ("3 Funnel", "Purchase Sessions (strict)", "SUM(rpt_funnel_daily[s4_purchase])", INT),
    ("3 Funnel", "Strict Purchase Sessions with Eligible Txn", "SUM(rpt_funnel_daily[s4_purchase_kpi])", INT),
    ("3 Funnel", "View to Cart %", "DIVIDE([Add to Cart Sessions], [View Item Sessions])", PCT),
    ("3 Funnel", "Cart to Checkout %", "DIVIDE([Begin Checkout Sessions], [Add to Cart Sessions])", PCT),
    ("3 Funnel", "Strict Checkout Completion %", "DIVIDE([Purchase Sessions (strict)], [Begin Checkout Sessions])", PCT),
    ("3 Funnel", "Funnel Sessions",
     "SWITCH(SELECTEDVALUE(funnel_stage[stage_order]), 1, [View Item Sessions], 2, [Add to Cart Sessions], "
     "3, [Begin Checkout Sessions], 4, [Purchase Sessions (strict)])", INT),
    ("3 Funnel", "Checkout Stage Rate",
     "VAR base = [Begin Checkout Sessions] RETURN DIVIDE(SWITCH(SELECTEDVALUE(checkout_stage[stage_order]), 1, base, "
     "2, [Shipping Info Sessions], 3, [Payment Info Sessions], 4, [Purchase Sessions (strict)]), base)", PCT),
    ("3 Funnel", "Mean Checkout to Purchase (min)",
     "DIVIDE(SUM(rpt_funnel_daily[sum_sec_checkout_to_purchase]), [Purchase Sessions (strict)]) / 60", "#,0.0"),
    ("4 Checkout (fixed)", "Strict Checkout Sessions (fixed)",
     "IF(HASONEVALUE(checkout_completion[seg]), SUM(checkout_completion[strict_checkout_sessions]))", INT),
    ("4 Checkout (fixed)", "Strict Completion (fixed)",
     "IF(HASONEVALUE(checkout_completion[seg]), DIVIDE(SUM(checkout_completion[strict_completed_sessions]), SUM(checkout_completion[strict_checkout_sessions])))", PCT),
    ("4 Checkout (fixed)", "Strict Completion, Eligible Txn (fixed)",
     "IF(HASONEVALUE(checkout_completion[seg]), DIVIDE(SUM(checkout_completion[strict_completed_kpi_sessions]), SUM(checkout_completion[strict_checkout_sessions])))", PCT),
    ("4 Checkout (fixed)", "All-Checkout Sessions (fixed)",
     "IF(HASONEVALUE(checkout_completion[seg]), SUM(checkout_completion[all_checkout_sessions]))", INT),
    ("4 Checkout (fixed)", "All-Checkout Completion (fixed)",
     "IF(HASONEVALUE(checkout_completion[seg]), DIVIDE(SUM(checkout_completion[all_completed_sessions]), SUM(checkout_completion[all_checkout_sessions])))", PCT),
    ("4 Checkout (fixed)", "Median Checkout to Purchase (s, fixed)",
     "IF(HASONEVALUE(checkout_completion[seg]), MAX(checkout_completion[median_sec_checkout_to_purchase]))", "#,0"),
    ("5 Journeys (fixed)", "7-Day Eligible Users (fixed)", "IF(HASONEVALUE(journey_7d[seg]), SUM(journey_7d[eligible_users]))", INT),
    ("5 Journeys (fixed)", "7-Day Purchase Rate (fixed)",
     "IF(HASONEVALUE(journey_7d[seg]), DIVIDE(SUM(journey_7d[purchase_7d]), SUM(journey_7d[eligible_users])))", "0.00%"),
    ("5 Journeys (fixed)", "Same-Session Purchase Rate (fixed)",
     "IF(HASONEVALUE(journey_7d[seg]), DIVIDE(SUM(journey_7d[purchase_same_session]), SUM(journey_7d[eligible_users])))", "0.00%"),
    ("5 Journeys (fixed)", "Cross-Session Share of 7-Day Buyers (fixed)",
     "IF(HASONEVALUE(journey_7d[seg]), DIVIDE(SUM(journey_7d[purchase_cross_session]), SUM(journey_7d[purchase_7d])))", PCT),
    ("6 Acquisition", "Users First Seen", "SUM(rpt_acquisition_daily[users])", INT),
    ("6 Acquisition", "New Users (observed first_visit)", "SUM(rpt_acquisition_daily[users_with_first_visit])", INT),
    ("6 Acquisition", "Acquired Purchasers", "SUM(rpt_acquisition_daily[purchasers])", INT),
    ("6 Acquisition", "Acquisition Purchaser Rate", "DIVIDE([Acquired Purchasers], [Users First Seen])", "0.00%"),
    ("6 Acquisition", "Acquisition Revenue (USD)", "SUM(rpt_acquisition_daily[kpi_revenue_usd])", USD),
    ("6 Acquisition", "Revenue per Acquired User (USD)", "DIVIDE([Acquisition Revenue (USD)], [Users First Seen])", USD2),
    ("6 Acquisition", "Acquisition Purchaser Rate (excl. Unknown)",
     'CALCULATE([Acquisition Purchaser Rate], KEEPFILTERS(dim_acquisition_channel[acquisition_channel] <> "Unknown"))', "0.00%"),
    ("7 Retention", "Exact D1 Retention (by cohort date)",
     "DIVIDE(CALCULATE(SUM(rpt_retention_cohort[retained_users]), rpt_retention_cohort[day_n] = 1), "
     "CALCULATE(SUM(rpt_retention_cohort[eligible_users]), rpt_retention_cohort[day_n] = 1))", "0.0%"),
    ("7 Retention", "Retention Rate", "DIVIDE(SUM(retention_cohort_matrix[retained]), SUM(retention_cohort_matrix[eligible]))", "0.0%"),
    ("7 Retention", "D1-7 Range Retention by Channel (excl. Unknown)",
     'CALCULATE(DIVIDE(SUM(retention_segments[retained]), SUM(retention_segments[eligible])), '
     f'retention_segments[window] = "{WINDOWS["D1-7"]}", retention_segments[dim] = "acquisition_channel", '
     'KEEPFILTERS(retention_segments[seg] <> "Unknown"))', "0.0%"),
]
for c, w in WINDOWS.items():
    MEASURES.append(("7 Retention", f"{w} Retention (all cohorts)",
                     f'CALCULATE(DIVIDE(SUM(retention_segments[retained]), SUM(retention_segments[eligible])), '
                     f'retention_segments[dim] = "All", retention_segments[window] = "{w}")', "0.00%"))
MEASURES += [
    ("8 Repeat (fixed)", "Repeat Purchaser Share",
     "DIVIDE(SUM(repeat_purchase[purchasers_2_tx]) + SUM(repeat_purchase[purchasers_3plus_tx]), SUM(repeat_purchase[purchasers]))", PCT),
    ("8 Repeat (fixed)", "Repeat Purchaser Revenue Share",
     "DIVIDE(SUM(repeat_purchase[repeat_purchaser_revenue_usd]), SUM(repeat_purchase[revenue_usd]))", PCT),
    ("8 Repeat (fixed)", "Second Order within 24h Share",
     "DIVIDE(SUM(repeat_purchase[second_tx_within_24h]), SUM(repeat_purchase[purchasers_2_tx]) + SUM(repeat_purchase[purchasers_3plus_tx]))", PCT),
    ("8 Repeat (fixed)", "30-Day Repeat Rate (eligible buyers)",
     "DIVIDE(SUM(repeat_purchase[repeat_within_30d]), SUM(repeat_purchase[eligible_30d]))", PCT),
]
MEASURE_NAMES = {m[1] for m in MEASURES}


def measures_table():
    lines = [f"table {MT}", f"\tlineageTag: {tag(MT)}", ""]
    for folder, name, dax, fmt in MEASURES:
        lines += [f"\tmeasure {q(name)} = {dax}", f"\t\tformatString: {fmt}", f"\t\tdisplayFolder: {folder}",
                  f"\t\tlineageTag: {tag('m.' + name)}", ""]
    lines += ["\tcolumn Placeholder", "\t\tdataType: string", "\t\tisHidden", f"\t\tlineageTag: {tag(MT + '.Placeholder')}",
              "\t\tsummarizeBy: none", "\t\tsourceColumn: Placeholder", "",
              f"\tpartition {MT} = m", "\t\tmode: import", "\t\tsource = #table(type table [Placeholder = text], {})", ""]
    return "\n".join(lines)


CSV_TABLES = ["dim_date", "rpt_session_daily", "rpt_funnel_daily", "rpt_revenue_daily", "rpt_acquisition_daily",
              "rpt_retention_cohort", "rpt_kpi_summary", "checkout_completion", "journey_7d",
              "retention_cohort_matrix", "retention_segments", "repeat_purchase"]
RELATIONSHIPS = [  # (from table.column, to table.column) many-to-one, single direction
    ("rpt_session_daily.session_date", "dim_date.date"), ("rpt_funnel_daily.session_date", "dim_date.date"),
    ("rpt_revenue_daily.transaction_date", "dim_date.date"), ("rpt_acquisition_daily.first_seen_date", "dim_date.date"),
    ("rpt_retention_cohort.cohort_date", "dim_date.date"),
    ("rpt_session_daily.device_category", "dim_device.device_category"),
    ("rpt_funnel_daily.device_category", "dim_device.device_category"),
    ("rpt_revenue_daily.device_category", "dim_device.device_category"),
    ("rpt_acquisition_daily.first_device_category", "dim_device.device_category"),
    ("rpt_session_daily.session_channel", "dim_session_channel.session_channel"),
    ("rpt_funnel_daily.session_channel", "dim_session_channel.session_channel"),
    ("rpt_revenue_daily.session_channel", "dim_session_channel.session_channel"),
    ("rpt_acquisition_daily.acquisition_channel", "dim_acquisition_channel.acquisition_channel"),
    ("rpt_revenue_daily.acquisition_channel", "dim_acquisition_channel.acquisition_channel"),
]


def build_model():
    if SM.exists():
        shutil.rmtree(SM)
    (SM / "definition/tables").mkdir(parents=True)
    sd = pd.read_csv(DATA / "rpt_session_daily.csv")
    ad = pd.read_csv(DATA / "rpt_acquisition_daily.csv")
    tables = {n: csv_table(n) for n in CSV_TABLES}
    tables["dim_device"] = static_table("dim_device", [("device_category", "string")],
                                        [[v] for v in sorted(sd.device_category.unique())])
    tables["dim_session_channel"] = static_table("dim_session_channel", [("session_channel", "string")],
                                                 [[v] for v in sorted(sd.session_channel.unique())])
    tables["dim_acquisition_channel"] = static_table("dim_acquisition_channel", [("acquisition_channel", "string")],
                                                     [[v] for v in sorted(ad.acquisition_channel.unique())])
    tables["funnel_stage"] = static_table("funnel_stage", [("stage", "string"), ("stage_order", "int64")],
                                          [["View item", 1], ["Add to cart", 2], ["Begin checkout", 3], ["Purchase", 4]],
                                          {"stage": "stage_order"})
    tables["checkout_stage"] = static_table("checkout_stage", [("stage", "string"), ("stage_order", "int64")],
                                            [["Checkout", 1], ["Shipping info", 2], ["Payment info", 3], ["Purchase", 4]],
                                            {"stage": "stage_order"})
    tables[MT] = measures_table()
    # retention matrix window sort
    tables["retention_cohort_matrix"] = tables["retention_cohort_matrix"].replace(
        "\t\tsourceColumn: window\n", "\t\tsourceColumn: window\n\t\tsortByColumn: window_order\n")
    for n, txt in tables.items():
        (SM / f"definition/tables/{n}.tmdl").write_text(txt, encoding="utf-8")
    data_folder = str(DATA) + "\\" if LOCAL else PLACEHOLDER_FOLDER
    (SM / "definition/expressions.tmdl").write_text(
        f'expression DataFolder = "{data_folder}" meta [IsParameterQuery = true, Type = "Text", IsParameterQueryRequired = true]\n'
        f"\tlineageTag: {tag('DataFolder')}\n\n\tannotation PBI_ResultType = Text\n", encoding="utf-8")
    rel = "\n".join(f"relationship {tag(a + b)}\n\tfromColumn: {a}\n\ttoColumn: {b}\n" for a, b in RELATIONSHIPS)
    (SM / "definition/relationships.tmdl").write_text(rel, encoding="utf-8")
    (SM / "definition/database.tmdl").write_text("database\n\tcompatibilityLevel: 1600\n", encoding="utf-8")
    refs = "\n".join(f"ref table {q(n)}" for n in tables)
    (SM / "definition/model.tmdl").write_text(
        "model Model\n\tculture: en-US\n\tdefaultPowerBIDataSourceVersion: powerBI_V3\n\tdiscourageImplicitMeasures\n"
        "\tsourceQueryCulture: en-US\n\tdataAccessOptions\n\t\tlegacyRedirects\n\t\treturnErrorValuesAsNull\n\n"
        f"{refs}\n", encoding="utf-8")
    (SM / "definition.pbism").write_text(json.dumps(
        {"$schema": f"{SCHEMA}/item/semanticModel/definitionProperties/1.0.0/schema.json", "version": "4.2", "settings": {}},
        indent=2), encoding="utf-8")


# ---------------------------------------------------------------- 3. report (PBIR)
def lit(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return f"{v}L"
    if isinstance(v, float):
        return f"{v}D"
    return "'" + str(v).replace("'", "''") + "'"


L = lambda v: {"expr": {"Literal": {"Value": lit(v)}}}
C = lambda hexc: {"solid": {"color": L(hexc)}}


def field(kind, entity, prop):
    return {kind: {"Expression": {"SourceRef": {"Entity": entity}}, "Property": prop}}


def proj(kind, entity, prop, display=None):
    p = {"field": field(kind, entity, prop), "queryRef": f"{entity}.{prop}", "nativeQueryRef": display or prop}
    if display:
        p["displayName"] = display
    return p


def M(m):
    """Measure projection; m is a name or (name, short display name)."""
    return proj("Measure", MT, *m) if isinstance(m, tuple) else proj("Measure", MT, m)


COL = lambda t, c, d=None: proj("Column", t, c, d)
NOPAD = [{"properties": {k: L(0.0) for k in ("top", "bottom", "left", "right")}}]
NONE_UNITS = L(1.0)  # display units "None": avoids 0.00M / 0K on small counts


def vco(title=None, panel=True, bg="#FFFFFF"):
    o = {"title": [{"properties": {"show": L(bool(title))}}],
         "background": [{"properties": {"show": L(panel), "color": C(bg), "transparency": L(0.0)}}],
         "border": [{"properties": {"show": L(panel), "color": C(LINE), "radius": L(6.0)}}],
         "dropShadow": [{"properties": {"show": L(False)}}]}
    if title:
        o["title"][0]["properties"].update({"text": L(title), "fontSize": L(10.0), "fontColor": C(INK),
                                            "fontFamily": L("Segoe UI Semibold"), "titleWrap": L(True)})
    if not panel:  # theme padding (8/10 px) clipped textboxes, buttons and shapes
        o["padding"] = NOPAD
    return o


class Page:
    def __init__(self, name, display):
        self.name, self.display, self.visuals, self.z = name, display, [], 0

    def add(self, vid, x, y, w, h, vtype, roles=None, objects=None, container=None, sort=None, link=None):
        self.z += 1000
        v = {"visualType": vtype}
        if roles:
            v["query"] = {"queryState": {r: {"projections": p} for r, p in roles.items()}}
            if sort:
                v["query"]["sortDefinition"] = {"sort": [{"field": sort, "direction": "Ascending"}], "isDefaultSort": True}
        if objects:
            v["objects"] = objects
        v["visualContainerObjects"] = container if container is not None else vco()
        if link:
            v["visualContainerObjects"]["visualLink"] = [{"properties": link}]
        v["drillFilterOtherVisuals"] = True
        self.visuals.append({"$schema": f"{SCHEMA}/item/report/definition/visualContainer/{V_VC}/schema.json",
                             "name": vid, "position": {"x": x, "y": y, "z": self.z, "height": h, "width": w,
                                                       "tabOrder": self.z}, "visual": v})


def text(page, vid, x, y, w, h, paragraphs, panel=False, bg="#FFFFFF"):
    """paragraphs: list of [(text, size_pt, color, bold)] runs per paragraph."""
    paras = [{"textRuns": [{"value": t, "textStyle": {"fontFamily": "Segoe UI Semibold" if b else "Segoe UI",
                                                      "fontSize": f"{s}pt", "color": c}} for t, s, c, b in runs]}
             for runs in paragraphs]
    page.add(vid, x, y, w, h, "textbox", objects={"general": [{"properties": {"paragraphs": paras}}]},
             container=vco(panel=panel, bg=bg))


def shape(page, vid, x, y, w, h, fill):
    page.add(vid, x, y, w, h, "shape", objects={
        "shape": [{"properties": {"tileShape": L("rectangle")}}],
        "fill": [{"properties": {"show": L(True)}},
                 {"properties": {"fillColor": C(fill), "transparency": L(0.0)}, "selector": {"id": "default"}}],
        "outline": [{"properties": {"show": L(False)}}]}, container=vco(panel=False))


def button(page, vid, x, y, w, h, label, fill, font, link, bold=False, outline=None):
    """'show' toggles carry no selector; state styling uses selector id=default (as Desktop saves buttons)."""
    st = {"id": "default"}
    page.add(vid, x, y, w, h, "actionButton", objects={
        "icon": [{"properties": {"show": L(False)}}],
        "text": [{"properties": {"show": L(True)}},
                 {"properties": {"text": L(label), "fontColor": C(font), "fontSize": L(10.0),
                                 "fontFamily": L("Segoe UI Semibold" if bold else "Segoe UI"),
                                 "horizontalAlignment": L("left" if outline is None else "center"),
                                 "verticalAlignment": L("middle"),
                                 "leftMargin": L(14.0 if outline is None else 0.0)}, "selector": st}],
        "fill": [{"properties": {"show": L(True)}},
                 {"properties": {"fillColor": C(fill), "transparency": L(0.0)}, "selector": st}],
        "outline": [{"properties": {"show": L(outline is not None)}},
                    {"properties": {**({"lineColor": C(outline)} if outline else {}), "roundEdge": L(4.0)},
                     "selector": st}]},
        container=vco(panel=False), link=link)


PAGES = [("ExecutiveOverview", "Executive Overview"), ("ConversionCheckout", "Conversion & Checkout"),
         ("AcquisitionEngagement", "Acquisition & Engagement"), ("RetentionBehavior", "Retention & Customer Behavior")]
NAV_LABELS = ["Executive Overview", "Conversion & Checkout", "Acquisition & Engagement", "Retention & Behavior"]


def chrome(page, title, subtitle):
    shape(page, "nav_bg", 0, 0, 200, 720, NAVY)
    text(page, "nav_brand", 16, 14, 176, 64, [[("DIGITAL PRODUCT ANALYTICS", 8, MUTED, True)],
                                             [("Conversion Intelligence", 13, "#FFFFFF", True)]])
    text(page, "nav_label", 16, 90, 176, 22, [[("REPORT PAGES", 8, MUTED, True)]])
    for i, (pid, _) in enumerate(PAGES):
        y, active = 116 + i * 46, pid == page.name
        button(page, f"nav_{i}", 8, y, 184, 38, NAV_LABELS[i], NAVY2 if active else NAVY,
               "#FFFFFF" if active else "#CBD5E1",
               {"show": L(True), "type": L("PageNavigation"), "navigationSection": L(pid)}, bold=active)
        if active:
            shape(page, f"nav_active_{i}", 8, y, 4, 38, TEAL)
    text(page, "nav_footer", 16, 596, 176, 116, [
        [("Source: GA4 obfuscated sample e-commerce (BigQuery public data)", 8, MUTED, False)],
        [("Nov 2020 – Jan 2021 · aggregated, no identifiers", 8, MUTED, False)],
        [("Financial KPIs use eligible transactions only", 8, MUTED, False)]])
    text(page, "hdr_title", 216, 4, 1044, 36, [[(title, 16, INK, True)]])
    text(page, "hdr_sub", 216, 40, 1044, 22, [[(subtitle, 9, INK2, False)]])
    button(page, "clear_filters", 1148, 76, 112, 36, "Clear filters", "#FFFFFF", BLUE,
           {"show": L(True), "type": L("ClearAllSlicers")}, bold=True, outline="#CBD5E1")


def slicer(page, vid, x, w, table, column, label, mode):
    page.add(vid, x, 66, w, 54, "slicer", roles={"Values": [COL(table, column, label)]}, objects={
        "data": [{"properties": {"mode": L(mode)}}],
        "header": [{"properties": {"show": L(True), "fontColor": C(INK2), "textSize": L(9.0)}}]},
        container=vco(panel=True))


def cards(page, prefix, measures, y=132, h=84):
    n = len(measures)
    w = (1048 - 12 * (n - 1)) // n
    for i, m in enumerate(measures):
        page.add(f"{prefix}{i}", 216 + i * (w + 12), y, w, h, "card", roles={"Values": [M(m)]}, objects={
            "labels": [{"properties": {"fontSize": L(20.0), "color": C(INK), "fontFamily": L("Segoe UI Semibold"),
                                       "labelDisplayUnits": NONE_UNITS}}],
            "categoryLabels": [{"properties": {"show": L(True), "fontSize": L(9.0), "color": C(INK2)}}]})


def takeaways(page, x, y, w, h, bullets):
    """Static text: fixed-period findings, visually distinct from the filter-responsive visuals."""
    text(page, "takeaways", x, y, w, h, [[("Fixed-period insights · Nov 2020–Jan 2021 · not affected by filters",
                                           9, INK, True)]] +
         [[("▪ ", 9, TEAL, True), (b, 9, INK2, False)] for b in bullets], panel=True, bg="#F8FAFC")


def chart(page, vid, x, y, w, h, vtype, title, category, measures, series=None, sort=None, color=BLUE):
    roles = {"Category": [category], "Y": [M(m) for m in measures]}
    if series:
        roles["Series"] = [series]
    line = vtype == "lineChart"
    obj = {"labels": [{"properties": {"show": L(not line), "fontSize": L(8.0), "color": C(INK),
                                      "labelDisplayUnits": NONE_UNITS,
                                      **({} if line else {"labelPosition": L("OutsideEnd")})}}],
           "legend": [{"properties": {"show": L(series is not None), "position": L("Top"), "fontSize": L(8.0)}}],
           "categoryAxis": [{"properties": {"fontSize": L(8.0), "labelColor": C(INK2), "maxMarginFactor": L(40.0)}}],
           "valueAxis": [{"properties": {"show": L(line), "fontSize": L(8.0), "labelColor": C(INK2),
                                         "gridlineColor": C(LINE), "labelDisplayUnits": NONE_UNITS}}]}
    if not series:
        obj["dataPoint"] = [{"properties": {"fill": C(color)}}]
    if line:
        obj["lineStyles"] = [{"properties": {"strokeWidth": L(2)}}]
    page.add(vid, x, y, w, h, vtype, roles=roles, objects=obj, container=vco(title), sort=sort)


def table(page, vid, x, y, w, h, title, columns, widths, sort=None):
    """Explicit column widths (sum + padding < visual width) and short headers: no horizontal scroll."""
    assert len(columns) == len(widths) and sum(widths) + 24 <= w, vid
    page.add(vid, x, y, w, h, "tableEx", roles={"Values": columns}, objects={
        "total": [{"properties": {"totals": L(False)}}],
        "columnHeaders": [{"properties": {"fontSize": L(8.0), "fontColor": C("#334155"), "backColor": C("#F8FAFC"),
                                          "wordWrap": L(True), "autoSizeColumnWidth": L(False)}}],
        "values": [{"properties": {"fontSize": L(8.0)}}],
        "columnWidth": [{"properties": {"value": L(float(cw))}, "selector": {"metadata": c["queryRef"]}}
                        for c, cw in zip(columns, widths)]}, container=vco(title), sort=sort)


def multirow(page, vid, x, y, w, h, title, measures):
    page.add(vid, x, y, w, h, "multiRowCard", roles={"Values": [M(m) for m in measures]}, objects={
        "dataLabels": [{"properties": {"fontSize": L(13.0), "color": C(INK)}}],
        "categoryLabels": [{"properties": {"fontSize": L(8.0), "color": C(INK2)}}],
        "cardTitle": [{"properties": {"show": L(False)}}]}, container=vco(title))


def heatmap_fill(measure_field, lo, hi):
    """Gradient FillRule: colours are bare Literal nodes (an 'expr' wrapper here made the matrix fail to render)."""
    lit_ = lambda v: {"Literal": {"Value": lit(v)}}
    return {"solid": {"color": {"expr": {"FillRule": {"Input": measure_field, "FillRule": {"linearGradient2": {
        "min": {"color": lit_(lo)}, "max": {"color": lit_(hi)},
        "nullColoringStrategy": {"strategy": lit_("noColor")}}}}}}}}


def build_pages():
    pages = []
    date_s = lambda p: slicer(p, "slicer_date", 216, 300, "dim_date", "date", "Date", "Between")
    dev_s = lambda p: slicer(p, "slicer_device", 528, 170, "dim_device", "device_category", "Device", "Dropdown")

    p = Page(*PAGES[0])
    chrome(p, "Executive Overview", "Cards and charts respond to date, device and session-channel filters · "
                                    "panels marked 'fixed period' cover Nov 2020–Jan 2021 and ignore filters")
    date_s(p), dev_s(p)
    slicer(p, "slicer_channel", 710, 200, "dim_session_channel", "session_channel", "Session channel", "Dropdown")
    cards(p, "kpi", ["Revenue (USD)", "Eligible Transactions", "AOV (USD)", "Sessions", "Session Conversion Rate",
                     "Engaged Session Rate"])
    chart(p, "rev_trend", 216, 228, 512, 250, "lineChart", "Revenue (USD) by day · eligible transactions",
          COL("dim_date", "date", "Date"), ["Revenue (USD)"])
    table(p, "month_tbl", 740, 228, 520, 250, "Monthly KPIs · fixed period (users are distinct per period)",
          [COL("rpt_kpi_summary", "period", "Period"), M(("Period Sessions", "Sessions")),
           M(("Period Session Conversion", "Session conv.")), M(("Period Transactions", "Txns")),
           M(("Period Revenue (USD)", "Revenue")), M(("Period Users", "Users")),
           M(("Period Purchasers", "Buyers")), M(("Period User Conversion", "User conv."))],
          [64, 64, 62, 48, 72, 64, 52, 62], sort=field("Column", "rpt_kpi_summary", "period"))
    chart(p, "rev_device", 216, 490, 300, 218, "clusteredBarChart", "Revenue (USD) by device",
          COL("dim_device", "device_category", "Device"), ["Revenue (USD)"])
    multirow(p, "purchase_recon", 528, 490, 340, 218, "Purchase events vs eligible transactions",
             [("Purchase Events (behavioural)", "Purchase events"),
              ("Behavioural Purchase Sessions", "Purchase sessions"), ("Eligible Transactions", "Eligible txns"),
              ("Excluded Transactions", "Excluded txns"), ("Purchasers (fixed period)", "Buyers (fixed)"),
              ("User Conversion (fixed period)", "User conv. (fixed)")])
    takeaways(p, 880, 490, 380, 218, [
        "December generated 51.5% of revenue; session conversion fell from 1.52% (Dec) to 0.71% (Jan).",
        "AOV declined $74.00 → $68.66 → $63.51 from November to January.",
        "5,692 behavioural purchase events reduce to 4,436 eligible transactions ($306,678) after removing "
        "invalid IDs, duplicates and 15 conflicting IDs ($962).",
        "Users and buyers are distinct counts, so they are shown for fixed periods only."])
    pages.append(p)

    p = Page(*PAGES[1])
    chrome(p, "Conversion & Checkout", "Cards, funnel and checkout stages respond to filters · completion table "
                                       "and 7-day journeys are fixed-period comparisons")
    date_s(p), dev_s(p)
    slicer(p, "slicer_channel", 710, 200, "dim_session_channel", "session_channel", "Session channel", "Dropdown")
    cards(p, "kpi", [("View to Cart %", "View → cart"), ("Cart to Checkout %", "Cart → checkout"),
                     ("Strict Checkout Completion %", "Strict checkout completion"),
                     ("Strict Purchase Sessions with Eligible Txn", "Purchase sessions (eligible txn)")])
    p.add("funnel", 216, 228, 400, 230, "funnel", roles={"Category": [COL("funnel_stage", "stage", "Stage")],
                                                         "Y": [M(("Funnel Sessions", "Sessions"))]},
          objects={"dataPoint": [{"properties": {"fill": C(BLUE)}}],
                   "labels": [{"properties": {"show": L(True), "fontSize": L(9.0), "color": C(INK),
                                              "labelPosition": L("OutsideEnd"), "labelDisplayUnits": NONE_UNITS}}],
                   "categoryAxis": [{"properties": {"fontSize": L(9.0), "color": C(INK2)}}],
                   "percentBarLabel": [{"properties": {"show": L(True), "color": C(INK2)}}]},
          container=vco("Strict same-session funnel (sessions, ordered steps)"),
          sort=field("Column", "funnel_stage", "stage"))
    chart(p, "checkout_stages", 628, 228, 632, 230, "clusteredColumnChart",
          "Checkout stages as % of strict checkout sessions, by device (tablet: n=113 sessions)",
          COL("checkout_stage", "stage", "Stage"), [("Checkout Stage Rate", "Share of checkout sessions")],
          series=COL("dim_device", "device_category", "Device"), sort=field("Column", "checkout_stage", "stage"))
    table(p, "completion_tbl", 216, 470, 520, 238,
          "Checkout completion · fixed period · strict (view→cart→checkout) vs all checkout sessions",
          [COL("checkout_completion", "seg", "Device"), M(("Strict Checkout Sessions (fixed)", "Strict sessions")),
           M(("Strict Completion (fixed)", "Strict compl.")),
           M(("Strict Completion, Eligible Txn (fixed)", "Strict compl. (elig. txn)")),
           M(("All-Checkout Sessions (fixed)", "All sessions")), M(("All-Checkout Completion (fixed)", "All compl.")),
           M(("Median Checkout to Purchase (s, fixed)", "Median sec."))],
          [62, 72, 66, 84, 70, 64, 62])
    table(p, "journey_tbl", 748, 470, 512, 148, "Ordered 7-day user journeys · fixed period (first view ≤ 24 Jan)",
          [COL("journey_7d", "seg", "Device"), M(("7-Day Eligible Users (fixed)", "Eligible users")),
           M(("7-Day Purchase Rate (fixed)", "7-day purchase")),
           M(("Same-Session Purchase Rate (fixed)", "Same-session")),
           M(("Cross-Session Share of 7-Day Buyers (fixed)", "Cross-session share"))],
          [72, 90, 90, 90, 112])
    takeaways(p, 748, 626, 512, 82, [
        "Biggest loss is view → cart (19.7%); devices differ by < 1 pt.",
        "2,546 strict sessions purchased with an eligible txn (2,792 transactions).",
        "37% of 7-day buyers convert in a later session; session funnels understate."])
    pages.append(p)

    p = Page(*PAGES[2])
    chrome(p, "Acquisition & Engagement", "First-user acquisition (one row per user) is separate from session "
                                          "attribution · the acquisition-channel slicer does not filter sessions")
    date_s(p), dev_s(p)
    slicer(p, "slicer_acq", 710, 200, "dim_acquisition_channel", "acquisition_channel", "Acquisition channel", "Dropdown")
    cards(p, "kpi", [("Users First Seen", "Users first seen"), ("New Users (observed first_visit)", "New users (first_visit)"),
                     ("Acquired Purchasers", "Acquired buyers"), ("Acquisition Purchaser Rate", "Buyer rate"),
                     ("Revenue per Acquired User (USD)", "Revenue per user")])
    acq = COL("dim_acquisition_channel", "acquisition_channel", "Acquisition channel")
    chart(p, "acq_users", 216, 228, 340, 240, "clusteredBarChart", "Users first seen by acquisition channel", acq,
          [("Users First Seen", "Users")])
    chart(p, "acq_rate", 568, 228, 340, 240, "clusteredBarChart",
          "Buyer rate by acquisition channel · excl. Unknown (2,900 users, 97% without first_visit)", acq,
          [("Acquisition Purchaser Rate (excl. Unknown)", "Buyer rate")], color=TEAL)
    chart(p, "acq_rev", 920, 228, 340, 240, "clusteredBarChart", "Revenue (USD) by acquisition channel", acq,
          [("Acquisition Revenue (USD)", "Revenue")])
    chart(p, "sess_conv", 216, 480, 340, 228, "clusteredBarChart",
          "Conversion by session channel · small n: Email 197, Affiliates 1,330 sessions",
          COL("dim_session_channel", "session_channel", "Session channel"),
          [("Session Conversion Rate", "Conversion")], color=TEAL)
    chart(p, "engaged_trend", 568, 480, 340, 228, "lineChart", "Engaged session rate by day",
          COL("dim_date", "date", "Date"), [("Engaged Session Rate", "Engaged rate")])
    takeaways(p, 920, 480, 340, 228, [
        "Excluding Unknown, first-user buyer rates are similar across channels (1.23–1.50%).",
        "59.9% of Referral session revenue comes from the store's own domains: fix referral exclusions first.",
        "28.3% of sessions have an Unknown session channel (0.16% conversion).",
        "Unknown acquisition (2,900 users, 5.52% buyer rate) is 97% users without an observed first_visit: excluded from rate comparisons."])
    pages.append(p)

    p = Page(*PAGES[3])
    chrome(p, "Retention & Customer Behavior", "Exact-day (returned on day N) and range (any day 1–N) retention are "
                                               "different metrics · blank = window incomplete, not 0% · date filter "
                                               "affects the daily D1 chart only")
    date_s(p)
    cards(p, "kpi", [(f"{w} Retention (all cohorts)", lab) for w, lab in zip(WINDOWS.values(), (
        "D1 · exact day", "D7 · exact day", "D30 · exact day", "D1–7 · any day (range)", "D1–30 · any day (range)"))])
    rate = field("Measure", MT, "Retention Rate")
    p.add("cohort_matrix", 216, 228, 560, 346, "pivotTable", roles={
        "Rows": [COL("retention_cohort_matrix", "cohort_week_label", "Cohort week")],
        "Columns": [COL("retention_cohort_matrix", "window", "Window")], "Values": [M(("Retention Rate", "Retention"))]},
        objects={"subTotals": [{"properties": {"rowSubtotals": L(False), "columnSubtotals": L(False)}}],
                 "values": [{"properties": {"fontSize": L(9.0), "fontColor": C(INK)}},
                            {"properties": {"backColor": heatmap_fill(rate, "#F8FAFC", "#93C5FD")},
                             "selector": {"data": [{"dataViewWildcard": {"matchingOption": 1}}],
                                          "metadata": f"{MT}.Retention Rate"}}],
                 "columnHeaders": [{"properties": {"fontSize": L(8.0), "backColor": C("#F8FAFC")}}],
                 "rowHeaders": [{"properties": {"fontSize": L(8.0)}}]},
        container=vco("Cohort retention by first_visit week · fixed period · blank = window incomplete"))
    chart(p, "ret_acq", 788, 228, 472, 170, "clusteredBarChart",
          "D1–7 range retention by acquisition channel · fixed (excl. Unknown, n=81)",
          COL("retention_segments", "seg", "Acquisition channel"),
          [("D1-7 Range Retention by Channel (excl. Unknown)", "D1–7 range")], color=TEAL)
    chart(p, "d1_trend", 788, 410, 472, 164, "lineChart", "Exact D1 retention by first_visit date (complete windows)",
          COL("dim_date", "date", "Cohort date"), [("Exact D1 Retention (by cohort date)", "D1 exact")])
    multirow(p, "repeat", 216, 586, 560, 122, "Repeat purchase · eligible transactions · fixed period",
             [("Repeat Purchaser Share", "Repeat buyers"), ("Repeat Purchaser Revenue Share", "Repeat revenue share"),
              ("Second Order within 24h Share", "2nd order < 24 h"),
              ("30-Day Repeat Rate (eligible buyers)", "30-day repeat (eligible)")])
    takeaways(p, 788, 586, 472, 122, [
        "Exact D7 0.67% vs range D1–7 7.86%: different metrics, not comparable.",
        "Late-December cohorts retain worst (D1–7 ≈5% vs 9–11% in November).",
        "11.8% repeat buyers = 24.7% of revenue; 57% of 2nd orders < 24 h (likely split orders)."])
    pages.append(p)
    return pages


def theme():
    return {
        "name": "Enterprise Intelligence",
        "dataColors": [BLUE, TEAL, "#D97706", "#7C3AED", "#64748B", "#DB2777", "#0891B2", "#65A30D"],
        "background": "#FFFFFF", "foreground": INK, "tableAccent": BLUE, "good": TEAL, "neutral": "#D97706", "bad": "#DC2626",
        "textClasses": {
            "callout": {"fontFace": "Segoe UI Semibold", "fontSize": 20, "color": INK},
            "title": {"fontFace": "Segoe UI Semibold", "fontSize": 10, "color": INK},
            "header": {"fontFace": "Segoe UI Semibold", "fontSize": 12, "color": INK},
            "label": {"fontFace": "Segoe UI", "fontSize": 9, "color": INK2}},
        "visualStyles": {
            "*": {"*": {
                "background": [{"show": True, "color": {"solid": {"color": "#FFFFFF"}}, "transparency": 0}],
                "border": [{"show": True, "color": {"solid": {"color": LINE}}, "radius": 6}],
                "dropShadow": [{"show": False}],
                "title": [{"fontFamily": "Segoe UI Semibold", "fontSize": 10, "fontColor": {"solid": {"color": INK}}}],
                "padding": [{"top": 8, "bottom": 8, "left": 10, "right": 10}]}},
            "page": {"*": {"background": [{"color": {"solid": {"color": CANVAS}}, "transparency": 0}],
                           "outspace": [{"color": {"solid": {"color": CANVAS}}, "transparency": 0}]}},
            "card": {"*": {"labels": [{"fontFamily": "Segoe UI Semibold", "fontSize": 20, "color": {"solid": {"color": INK}}}],
                           "categoryLabels": [{"fontFamily": "Segoe UI", "fontSize": 9, "color": {"solid": {"color": INK2}}}]}},
            "tableEx": {"*": {"grid": [{"gridHorizontalColor": {"solid": {"color": LINE}}, "rowPadding": 3}]}},
            "pivotTable": {"*": {"grid": [{"gridHorizontalColor": {"solid": {"color": LINE}}, "rowPadding": 3}]}}}}


def build_report():
    if RP.exists():
        shutil.rmtree(RP)
    d = RP / "definition"
    (d / "pages").mkdir(parents=True)
    res = RP / "StaticResources/RegisteredResources"
    res.mkdir(parents=True)
    th = json.dumps(theme(), indent=2)
    (res / "EnterpriseIntelligence.json").write_text(th, encoding="utf-8")
    (DASH / "theme").mkdir(exist_ok=True)
    (DASH / "theme/EnterpriseIntelligence.json").write_text(th, encoding="utf-8")
    w = lambda path, obj: path.write_text(json.dumps(obj, indent=2, ensure_ascii=False), encoding="utf-8")
    w(RP / "definition.pbir", {"$schema": f"{SCHEMA}/item/report/definitionProperties/2.0.0/schema.json",
                               "version": "4.0", "datasetReference": {"byPath": {"path": f"../{NAME}.SemanticModel"}}})
    w(d / "version.json", {"$schema": f"{SCHEMA}/item/report/definition/versionMetadata/1.0.0/schema.json", "version": "2.0.0"})
    w(d / "report.json", {
        "$schema": f"{SCHEMA}/item/report/definition/report/{V_REPORT}/schema.json",
        "themeCollection": {"customTheme": {"name": "EnterpriseIntelligence.json", "type": "RegisteredResources",
                                            "reportVersionAtImport": {"visual": V_VC, "report": V_REPORT, "page": V_PAGE}}},
        "resourcePackages": [{"name": "RegisteredResources", "type": "RegisteredResources", "items": [
            {"name": "EnterpriseIntelligence.json", "path": "EnterpriseIntelligence.json", "type": "CustomTheme"}]}],
        "settings": {"useStylableVisualContainerHeader": True, "exportDataMode": "AllowSummarized",
                     "defaultDrillFilterOtherVisuals": True, "allowChangeFilterTypes": True}})
    pages = build_pages()
    w(d / "pages/pages.json", {"$schema": f"{SCHEMA}/item/report/definition/pagesMetadata/1.1.0/schema.json",
                               "pageOrder": [pg.name for pg in pages], "activePageName": pages[0].name})
    for pg in pages:
        pd_ = d / "pages" / pg.name
        (pd_ / "visuals").mkdir(parents=True)
        w(pd_ / "page.json", {"$schema": f"{SCHEMA}/item/report/definition/page/{V_PAGE}/schema.json", "name": pg.name,
                              "displayName": pg.display, "displayOption": "FitToPage", "height": 720, "width": 1280})
        for v in pg.visuals:
            (pd_ / "visuals" / v["name"]).mkdir()
            w(pd_ / "visuals" / v["name"] / "visual.json", v)
    w(DASH / f"{NAME}.pbip", {"$schema": f"{SCHEMA}/pbip/pbipProperties/1.0.0/schema.json", "version": "1.0",
                              "artifacts": [{"report": {"path": f"{NAME}.Report"}}], "settings": {"enableAutoRecovery": True}})
    return pages


if __name__ == "__main__":
    prepare_data()
    build_model()
    pages = build_report()
    print(f"Built {NAME}.pbip: {len(MEASURES)} measures, {len(RELATIONSHIPS)} relationships, "
          f"{len(pages)} pages, {sum(len(p.visuals) for p in pages)} visuals")
