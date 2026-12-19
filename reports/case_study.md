# Case study: where the store loses buyers, and what to fix first

**Context.** The Google Merchandise Store's GA4 web data, 1 Nov 2020 to 31 Jan 2021: 4.3M events, 270,154 users (devices or
browsers), 360,129 sessions, 4,436 eligible transactions and $306,678 in revenue. The data is Google's obfuscated public sample,
so the figures show patterns and orders of magnitude rather than the store's real performance.

**Question.** Which improvements to engagement, conversion, checkout and retention would matter most, and can current
reporting be trusted to measure them?

**Approach.**
1. The raw events were cleaned in BigQuery, with explicit units: events, users, sessions and transactions.
2. Transactions were de-duplicated and validated, which reduced 5,692 purchase events to 4,436 eligible transactions.
3. Funnels were built from ordered same-session sequences and from 7-day user journeys, rather than from independent event
   totals.
4. Retention was measured on observed first-visit cohorts, with eligibility windows for censoring.

Every figure below was executed and reconciled ([validation](validation_and_testing.md)).

## Evidence
| # | Finding | Evidence | Implication |
|---|---|---|---|
| 1 | Product page → cart is the biggest loss | 19.7% of 77,020 view sessions add to cart; cart → checkout 35.7%; checkout → purchase 52.3%. Desktop 19.6% vs mobile 19.9% | The problem is the product page, not one device |
| 2 | Session funnels understate conversion | 7-day user purchase rate 3.76% vs 2.36% within the first-view session; 37.2% of buyers (788 of 2,119) finish later | Abandoned sessions are often deferred purchases: recover them |
| 3 | Checkout leaks before shipping, and tracking has gaps | 57.6% of 5,416 checkout sessions reach shipping; purchases (52.3%) exceed payment-step sessions (45.0%). Median checkout → purchase ≈200 s | Show shipping costs earlier; audit event coverage |
| 4 | Channel reporting is unreliable | 59.9% of Referral revenue ($99,900 of $166,691) comes from the store's own domains; 28.3% of sessions are "Unknown" (0.16% conversion). First-user purchaser rates span only 1.23–1.50% | Do not move budget on session attribution yet |
| 5 | Revenue is holiday-dependent | December produced 51.5% of revenue; session conversion went 1.07% → 1.52% → 0.71% (Nov → Jan); AOV $74.00 → $63.51 | January needs its own demand plan |
| 6 | First-week retention is weak, worst for holiday cohorts | Exact D1 4.40%, D7 0.67%; range D1–7 7.86%, D1–30 10.58%. D1–7 by cohort: 9.3–10.6% in November vs 5.1–5.4% in late December | Track range retention; intervene in days 1–7 |
| 7 | Repeat buyers are valuable, but some "repeats" are split orders | 11.8% of buyers (436) produce 24.7% of revenue ($75,759); 57.3% of second orders come within 24 h | Separate split orders before building loyalty KPIs |

**Illustrative sensitivity (arithmetic, not a forecast).** Suppose view → cart improves from 19.7% to 20.7%, and
downstream rates stay unchanged. That adds about 770 cart sessions and about 144 completed strict-funnel sessions over the
period (+5%).

## Prioritised actions
| Priority | Action | Why first | Success metric |
|---|---|---|---|
| 1 | Fix measurement: add the store's domains and payment gateways to referral exclusions; enforce UTM tagging; audit view, cart, shipping and payment event coverage | Every other decision depends on attribution and stage tracking (findings 3–4) | Self-referral revenue share → ~0%; Unknown session share falls; payment-step ≥ purchase sessions |
| 2 | A/B test product page elements: price and shipping visibility, availability, add-to-cart prominence | The largest volume loss, the same on every device (finding 1) | View → cart rate (sessions) |
| 3 | Show shipping costs earlier, shorten the shipping form, send 7-day abandoned-checkout reminders | The checkout leak is before shipping; 37% of buyers return later (findings 2–3) | Checkout → shipping rate; 7-day purchase rate |
| 4 | Report the 7-day user funnel alongside the session funnel | Session KPIs miss deferred purchases (finding 2) | 7-day purchase rate as a primary KPI |
| 5 | First-week lifecycle programme and a post-holiday plan | Retention and conversion drop after December (findings 5–6) | D1–7 range retention by cohort; January conversion |
| 6 | Repeat-purchase programme after split orders are identified | Repeat revenue is concentrated but partly overstated (finding 7) | 30-day repeat rate on genuine orders (12.4% baseline, eligible buyers) |

## Limitations
- **Obfuscated sample:** values are illustrative, and internal consistency is limited (for example, purchases exceed
  payment-step events).
- **Identity:** `user_pseudo_id` is a device or browser, so cross-device users split and retention is understated.
- **Period:** three holiday-heavy months cannot separate seasonality from trend. Users active before 1 Nov are
  left-censored, and late-January cohorts have short windows.
- **Small samples:** Email (197 sessions), Affiliates (1,330 sessions), tablet checkouts (113). "Unknown" acquisition
  (2,900 users, 97% without an observed first visit) is not a channel.
- **Not causal:** these are observational associations. Journeys are not product-matched, and quantiles are approximate.
  Each action above should be validated with an experiment.

Details: [EDA findings](04_eda_findings.md) · [data source](../docs/data_source.md) ·
[KPI definitions](../docs/cleaning_and_kpis.md#kpi-definitions) · [dashboard](../dashboard/README.md)
