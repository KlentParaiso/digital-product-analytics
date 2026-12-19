# Phase 4 — EDA, funnels, cohorts and retention

**Scope:** GA4 obfuscated sample, 2020-11-01 to 2021-01-31. Financial KPIs use KPI-eligible transactions only
(4,436; $306,678). All results are **associations in obfuscated data, not causal effects**.
Sources: `sql/eda/01–08` → `reports/query_outputs/`, rates and checks in `src/eda_analysis.py` → `eda_rates.csv`,
charts in `reports/figures/`. All 11 essential checks pass: totals reconcile to 360,129 sessions, 4,436
transactions, $306,678 and 270,154 users; funnels are non-increasing; retention eligibility matches Phase 3.

## Definitions clarified
- **The 2,546 figure counts sessions, not transactions.** It is the number of sessions that followed the strict same-session
  sequence view_item → add_to_cart → begin_checkout and then had a purchase event belonging to a KPI-eligible transaction.
  Those sessions contain **2,792 KPI transactions** timestamped at or after the strict checkout.
- **Checkout completion** (sessions):
  | Definition | Denominator | Completed (any purchase) | Rate | Completed (KPI) | Rate |
  |---|---:|---:|---:|---:|---:|
  | Strict: checkout reached via view → cart | 5,416 | 2,834 | 52.3% | 2,546 | 47.0% |
  | All-checkout: any begin_checkout; purchase after the first one | 11,106 | 4,845 | 43.6% | 4,021 | 36.2% |
- All 4,436 KPI transactions occur at or after a begin_checkout in the same session. The funnel gap is upstream
  (view/cart), not after checkout.

## Findings
**1. Revenue is holiday-concentrated, and January conversion halved.** December produced $157,859 (51.5% of revenue).
Session conversion: Nov 1.07% (1,155/108,401), Dec 1.52% (2,026/133,351), Jan 0.71% (840/118,377). AOV fell from
$74.00 (Nov) to $68.66 (Dec) to $63.51 (Jan). January revenue was 64% below December's.

**2. Product view → add to cart is the largest volume loss.** Of 77,020 sessions with a product view, 19.7% add to cart.
Cart → checkout is 35.7% and checkout → purchase is 52.3%, so 3.7% of view sessions purchase in the same session.
Devices are nearly identical (view → cart: desktop 19.6% of 44,819; mobile 19.9% of 30,501).

**3. Checkout loses most sessions before the shipping step.** Of 5,416 strict checkout sessions, 57.6% reach
add_shipping_info and 78.2% of those reach add_payment_info. Yet purchases (52.3%) exceed payment-step sessions (45.0%),
so shipping and payment events are not tracked for every purchase. The median time from checkout to purchase is about 200 s
on every device (approximate quantile). Device completion varies by only about 2 points (desktop 51.5%, mobile 53.4%, tablet 54.0%, n = 113).

**4. Session-only funnels understate conversion.** Among 56,320 users whose first product view allows a full 7-day window
(anchor ≤ 2021-01-24), **3.76% complete view → cart → checkout → purchase within 7 days**, versus 2.36% entirely in the
first-view session. **37.2% of 7-day purchasers (788 of 2,119) finish in a later session.** In addition, 41.5% of
sessions containing a purchase (2,014/4,848) are not reached by the in-session sequence. The median view → purchase time
among 7-day purchasers is 0.48 h, and they use 1.7 sessions on average.

**5. Session attribution is distorted; first-user acquisition performs similarly across channels.**
Referral sessions show the highest session conversion (2.45%, n = 84,909) and $166,691 of revenue. However, **59.9% of that revenue
($99,900) comes from the store's own domains (self-referrals)**. Session channel "Unknown" covers 28.3% of sessions (0.16% conversion).
By first-user acquisition, purchaser rates are close: Referral 1.50%, Organic 1.31%, Direct 1.31%,
Paid Search 1.27%, Other 1.23%. Organic Search brings the largest revenue share (34.7%). "Unknown" acquisition (2,900 users, 5.52%)
is mostly users without an observed first_visit and is not interpretable as a channel.

**6. Early retention is weak, and holiday cohorts retain worst.** Eligible-window rates: exact D1 4.40% (n = 255,189),
D7 0.67% (238,649), D30 0.13% (170,413). Range rates: D1–7 7.86% and D1–30 10.58%. Exact-day metrics therefore greatly
understate return behaviour. D1–7 by cohort week falls from 9.3–10.6% (November) to 5.1–5.4% (21 and 28 December),
then recovers to 6.7–7.9% in January. Acquisition channel and device differ by less than 0.5 points.

**7. Repeat buyers are few but valuable, and many "repeats" may be split orders.** 436 of 3,692 purchasers (11.8%) have two or more KPI
transactions and account for 24.7% of revenue ($75,759). Among those with a full window, 12.4% buy again within 30 days (365/2,937).
However, 57.3% of second transactions come within 24 hours (median 6 h), which suggests split or duplicate orders rather than true loyalty.

## Recommendations (prioritised)
1. **Fix measurement first (findings 3–5).** Add the store's own domains and payment gateways to the referral exclusion list.
   Enforce UTM tagging to shrink "Unknown". Audit view_item, add_to_cart, shipping and payment event coverage. Channel budget
   decisions based on session attribution are unreliable until this is done.
2. **Improve product page → cart conversion (finding 2).** This is the largest absolute loss. A/B test PDP elements
   (price/shipping visibility, availability, add-to-cart prominence) on desktop and mobile together.
3. **Reduce pre-shipping checkout abandonment and recover abandoned checkouts (findings 3–4).** Show shipping costs earlier and
   test a shorter shipping form. Use reminder emails or remarketing within 7 days, since 37% of buyers return to finish.
4. **Adopt the 7-day user-level funnel as the primary conversion KPI** alongside the session funnel (finding 4).
5. **Build a D1–7 lifecycle programme and a post-holiday plan (findings 1, 6).** Trigger re-engagement in the first week and plan
   January demand campaigns. Late-December cohorts need the most support.
6. **Post-purchase repeat programme (finding 7)**, after separating split orders from genuine repeat purchases.

## Phase 5 datasets (privacy-safe aggregates)
`data/powerbi/`: `dim_date`, `rpt_session_daily`, `rpt_funnel_daily`, `rpt_checkout_summary`, `rpt_acquisition_daily`,
`rpt_retention_cohort`, `rpt_revenue_daily`, `rpt_kpi_summary` (no identifiers). EDA aggregates in `reports/query_outputs/`.
Charts: `01_daily_trend`, `02_funnel_by_device`, `03_journey_7d`, `04_checkout_stages`, `05_channels`, `06_retention_cohorts`.
Some daily × segment rows have small counts. These are aggregated, obfuscated public data with no identifiers.

## Limitations
- Obfuscated sample with limited internal consistency. Absolute values are illustrative.
- `user_pseudo_id` is a device or browser, not a person, so retention and cross-session journeys are understated.
- Journeys are not product-matched (the purchase may not contain the viewed item). The anchor is the user's first product view only.
- Small samples: Email sessions (197), tablet checkouts (113), Affiliates (1,330 sessions).
- The holiday-heavy window means three months cannot separate seasonality from trend. Quantiles are approximate.
