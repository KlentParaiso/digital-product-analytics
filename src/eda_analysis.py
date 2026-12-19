"""Phase 4 EDA: derive rates from aggregate query outputs, run essential checks, save charts.

Input: reports/query_outputs/0[1-8]_*.csv, data/powerbi/rpt_*.csv (aggregates only).
Output: reports/query_outputs/eda_rates.csv, reports/figures/*.png, console summary.
"""
import pathlib

import matplotlib.pyplot as plt
import pandas as pd

ROOT = pathlib.Path(__file__).resolve().parents[1]
Q, P, FIG = ROOT / "reports/query_outputs", ROOT / "data/powerbi", ROOT / "reports/figures"
FIG.mkdir(parents=True, exist_ok=True)
C1, C2, C3 = "#257de0", "#f47230", "#00b894"  # validated categorical slots 1-3 (light surface)
INK, INK2, GRID = "#191919", "#666666", "#e6e6e6"
plt.rcParams.update({"font.size": 10, "axes.edgecolor": GRID, "axes.labelcolor": INK2, "xtick.color": INK2,
                     "ytick.color": INK2, "axes.spines.top": False, "axes.spines.right": False,
                     "axes.grid": True, "grid.color": GRID, "grid.linewidth": 0.8, "axes.axisbelow": True})

rd = lambda n: pd.read_csv(Q / f"{n}.csv")
daily, fun, chk, jrn, ch, ret, rep, refs = (rd(n) for n in (
    "01_kpi_daily", "02_funnel_segments", "03_checkout_completion", "04_journeys_7d",
    "05_channels", "06_retention_segments", "07_repeat_purchase", "08_referral_sources"))
kpi = pd.read_csv(P / "rpt_kpi_summary.csv")
pct = lambda a, b: round(100 * a / b, 2) if b else None
rows = []  # (analysis, segment, metric, value %, numerator, denominator)


def add(analysis, seg, metric, num, den):
    rows.append((analysis, seg, metric, pct(num, den), int(num), int(den)))


# --- Essential validation -------------------------------------------------------
checks = {
    "daily sessions = 360,129": daily.sessions.sum() == 360129,
    "daily KPI transactions = 4,436": daily.kpi_transactions.sum() == 4436,
    "daily KPI revenue = 306,678": round(daily.kpi_revenue_usd.sum()) == 306678,
    "funnel segments non-increasing": bool(((fun.s1_view_item >= fun.s2_add_to_cart) & (fun.s2_add_to_cart >= fun.s3_begin_checkout)
                                            & (fun.s3_begin_checkout >= fun.s4_purchase) & (fun.s4_purchase >= fun.s4_purchase_kpi)).all()),
    "device funnel sums = All": bool((fun[fun.dim == "device"].iloc[:, 2:].sum() == fun[fun.dim == "All"].iloc[0, 2:]).all()),
    "KPI tx after any checkout <= 4,436": int(chk.loc[chk.seg == "All", "kpi_tx_after_any_checkout"].iloc[0]) <= 4436,
    "journey eligible <= anchored, purchase split sums": bool((jrn.eligible_users <= jrn.anchored_users).all() and
        (jrn.purchase_same_session + jrn.purchase_cross_session == jrn.purchase_7d).all()),
    "acquisition users = 270,154; revenue both perspectives = 306,678": ch.loc[ch.perspective == "first_user_acquisition", "users"].sum() == 270154
        and round(ch.groupby("perspective").kpi_revenue_usd.sum()).eq(306678).all(),
    "retention exact D1/D7/D30 eligible match Phase 3 (238,649 / 170,413)": tuple(ret.loc[ret.dim == "All", ["elig_d7", "elig_d30"]].iloc[0]) == (238649, 170413),
    "retention retained <= eligible": bool((ret[["ret_d1", "ret_d7", "ret_d1_7"]].max(axis=1) <= ret.elig_d1).all()
        and (ret.ret_d1_30 <= ret.elig_d30).all() and (ret.ret_d1_7 >= ret.ret_d7).all()),
    "repeat purchasers sum = 3,692": int(rep.purchasers_1_tx[0] + rep.purchasers_2_tx[0] + rep.purchasers_3plus_tx[0]) == 3692,
}
for k, v in checks.items():
    print(f"[{'pass' if v else 'FAIL'}] {k}")

# --- Derived rates --------------------------------------------------------------
for _, r in kpi.iterrows():
    add("kpi_month", r.period, "session_conversion", r.sessions_with_kpi_transaction, r.sessions)
    add("kpi_month", r.period, "user_conversion", r.purchasers, r.users)
    add("kpi_month", r.period, "engaged_session_rate", r.engaged_sessions, r.sessions)
for _, r in fun.iterrows():
    s = f"{r.dim}:{r.seg}"
    add("funnel_same_session", s, "view_to_cart", r.s2_add_to_cart, r.s1_view_item)
    add("funnel_same_session", s, "cart_to_checkout", r.s3_begin_checkout, r.s2_add_to_cart)
    add("funnel_same_session", s, "checkout_to_purchase", r.s4_purchase, r.s3_begin_checkout)
    add("funnel_same_session", s, "view_to_purchase", r.s4_purchase, r.s1_view_item)
    add("funnel_same_session", s, "purchase_sessions_out_of_sequence", r.purchase_out_of_sequence, r.sessions_any_purchase)
for _, r in chk.iterrows():
    add("checkout", r.seg, "strict_completion", r.strict_completed_sessions, r.strict_checkout_sessions)
    add("checkout", r.seg, "all_checkout_completion", r.all_completed_sessions, r.all_checkout_sessions)
    add("checkout", r.seg, "strict_checkout_to_shipping", r.strict_shipping_sessions, r.strict_checkout_sessions)
    add("checkout", r.seg, "strict_shipping_to_payment", r.strict_payment_sessions, r.strict_shipping_sessions)
for _, r in jrn.iterrows():
    for m in ("cart_7d", "checkout_7d", "purchase_7d", "purchase_kpi_7d", "purchase_same_session"):
        add("journey_7d", r.seg, m, r[m], r.eligible_users)
    add("journey_7d", r.seg, "cross_session_share_of_purchasers", r.purchase_cross_session, r.purchase_7d)
for _, r in ch.iterrows():
    if r.perspective == "first_user_acquisition":
        add("acquisition", r.channel, "user_conversion", r.purchasers, r.users)
    else:
        add("session_attribution", r.channel, "session_conversion", r.converting_sessions, r.sessions)
for _, r in ret.iterrows():
    s = f"{r.dim}:{r.seg}"
    for m, e in (("ret_d1", "elig_d1"), ("ret_d7", "elig_d7"), ("ret_d1_7", "elig_d7"), ("ret_d30", "elig_d30"), ("ret_d1_30", "elig_d30")):
        if r[e]:
            add("retention", s, m, r[m], r[e])
rp = rep.iloc[0]
add("repeat", "All", "repeat_purchaser_share", rp.purchasers_2_tx + rp.purchasers_3plus_tx, rp.purchasers)
add("repeat", "All", "repeat_within_30d (eligible)", rp.repeat_within_30d, rp.eligible_30d)
add("repeat", "All", "second_tx_within_24h_share", rp.second_tx_within_24h, rp.purchasers_2_tx + rp.purchasers_3plus_tx)
add("repeat", "All", "repeat_purchaser_revenue_share", rp.repeat_purchaser_revenue_usd, rp.revenue_usd)
self_ref = refs[refs.session_source.str.contains("googlemerchandisestore", na=False)]
add("referral", "self-referral", "revenue_share_of_referral", self_ref.kpi_revenue_usd.sum(),
    ch.loc[(ch.perspective == "session_attribution") & (ch.channel == "Referral"), "kpi_revenue_usd"].sum())
rates = pd.DataFrame(rows, columns=["analysis", "segment", "metric", "value_pct", "numerator", "denominator"])
rates.to_csv(Q / "eda_rates.csv", index=False)
print(rates.to_string(index=False))

# --- Charts (static PNG, light surface, one axis each) ---------------------------
def save(fig, name):
    fig.tight_layout()
    fig.savefig(FIG / name, dpi=150, facecolor="white")
    plt.close(fig)


d = daily.assign(date=pd.to_datetime(daily.date))
fig, ax = plt.subplots(2, 1, figsize=(9, 5.5), sharex=True)
for a, col, title in ((ax[0], "sessions", "Sessions per day"), (ax[1], "kpi_revenue_usd", "KPI revenue per day (USD)")):
    a.plot(d.date, d[col], color=C1, linewidth=1, alpha=0.45)
    a.plot(d.date, d[col].rolling(7).mean(), color=C1, linewidth=2)
    a.set_title(f"{title} — daily (thin) and 7-day average (thick)", loc="left", color=INK, fontsize=10)
save(fig, "01_daily_trend.png")

dev = fun[fun.dim == "device"].set_index("seg")
steps = [("view_to_cart", "s2_add_to_cart", "s1_view_item"), ("cart_to_checkout", "s3_begin_checkout", "s2_add_to_cart"),
         ("checkout_to_purchase", "s4_purchase", "s3_begin_checkout")]
fig, ax = plt.subplots(figsize=(8, 4))
w = 0.26
for i, (devn, col) in enumerate(zip(("desktop", "mobile", "tablet"), (C1, C2, C3))):
    vals = [100 * dev.loc[devn, n] / dev.loc[devn, dn] for _, n, dn in steps]
    bars = ax.bar([x + (i - 1) * w for x in range(3)], vals, w - 0.03, color=col, label=f"{devn} (n={dev.loc[devn, 's1_view_item']:,} view sessions)")
    ax.bar_label(bars, fmt="%.0f%%", fontsize=8, color=INK2)
ax.set_xticks(range(3), [s[0].replace("_", " ") for s in steps])
ax.set_ylabel("Step conversion (% of previous step)")
ax.set_title("Same-session sequential funnel step rates by device", loc="left", color=INK)
ax.legend(frameon=False, fontsize=8)
save(fig, "02_funnel_by_device.png")

j = jrn[jrn.seg == "All"].iloc[0]
fig, ax = plt.subplots(figsize=(8, 3.2))
labels = ["Add to cart", "Begin checkout", "Purchase"]
vals = [100 * j[m] / j.eligible_users for m in ("cart_7d", "checkout_7d")]
ax.barh(labels[:2], vals, color=C1, height=0.5)
same, cross = 100 * j.purchase_same_session / j.eligible_users, 100 * j.purchase_cross_session / j.eligible_users
ax.barh(labels[2], same, color=C1, height=0.5, label=f"same session ({int(j.purchase_same_session):,})")
ax.barh(labels[2], cross, left=same + 0.05, color=C2, height=0.5, label=f"later session ({int(j.purchase_cross_session):,})")
for y, v in enumerate(vals + [same + cross]):
    ax.text(v + 0.3, y, f"{v:.1f}%", va="center", fontsize=8, color=INK2)
ax.invert_yaxis()
ax.set_xlabel(f"% of {int(j.eligible_users):,} eligible users reaching step within 7 days of first product view")
ax.set_title("Ordered 7-day journeys: 37% of purchasers complete in a later session", loc="left", color=INK)
ax.legend(frameon=False, fontsize=8, loc="lower right")
save(fig, "03_journey_7d.png")

ck = chk.set_index("seg")
stages = [("Checkout", "strict_checkout_sessions"), ("Shipping info", "strict_shipping_sessions"),
          ("Payment info", "strict_payment_sessions"), ("Purchase", "strict_completed_sessions")]
fig, ax = plt.subplots(figsize=(8, 4))
for i, (devn, col) in enumerate(zip(("desktop", "mobile", "tablet"), (C1, C2, C3))):
    vals = [100 * ck.loc[devn, c] / ck.loc[devn, "strict_checkout_sessions"] for _, c in stages]
    bars = ax.bar([x + (i - 1) * w for x in range(4)], vals, w - 0.03, color=col, label=f"{devn} (n={ck.loc[devn, 'strict_checkout_sessions']:,})")
    ax.bar_label(bars, fmt="%.0f%%", fontsize=8, color=INK2)
ax.set_xticks(range(4), [s for s, _ in stages])
ax.set_ylabel("% of strict checkout sessions")
ax.set_title("Checkout stages by device (purchase can exceed payment: stage tracking gaps)", loc="left", color=INK)
ax.legend(frameon=False, fontsize=8)
save(fig, "04_checkout_stages.png")

acq = ch[ch.perspective == "first_user_acquisition"].assign(rate=lambda x: 100 * x.purchasers / x.users)
ses = ch[ch.perspective == "session_attribution"].assign(rate=lambda x: 100 * x.converting_sessions / x.sessions)
fig, ax = plt.subplots(1, 2, figsize=(10, 4))
for a, df, n, title in ((ax[0], acq, "users", "First-user acquisition: purchasers / users"),
                        (ax[1], ses, "sessions", "Session attribution: converting / sessions")):
    df = df.sort_values("rate")
    a.barh(df.channel, df.rate, color=C1, height=0.55)
    for y, (v, cnt) in enumerate(zip(df.rate, df[n])):
        a.text(v + 0.05, y, f"{v:.2f}% (n={int(cnt):,})", va="center", fontsize=7, color=INK2)
    a.set_title(title, loc="left", color=INK, fontsize=10)
    a.set_xlim(0, df.rate.max() * 1.6)
save(fig, "05_channels.png")

wk = ret[(ret.dim == "cohort_week") & (ret.elig_d7 > 0) & (ret.seg != "2020-10-26")].copy()
wk["d1"], wk["d1_7"] = 100 * wk.ret_d1 / wk.elig_d1, 100 * wk.ret_d1_7 / wk.elig_d7
fig, ax = plt.subplots(figsize=(9, 3.8))
ax.plot(wk.seg, wk.d1_7, color=C1, linewidth=2, marker="o", markersize=5, label="Range D1–7 (active any day 1–7)")
ax.plot(wk.seg, wk.d1, color=C2, linewidth=2, marker="o", markersize=5, label="Exact D1")
ax.set_ylabel("% of eligible cohort users")
ax.set_ylim(0, None)
ax.tick_params(axis="x", labelrotation=45)
ax.set_title("Retention by first_visit cohort week (complete 7-day windows only)", loc="left", color=INK)
ax.legend(frameon=False, fontsize=8)
save(fig, "06_retention_cohorts.png")
print("charts:", sorted(p.name for p in FIG.glob("*.png")))
