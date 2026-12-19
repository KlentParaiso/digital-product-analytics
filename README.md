# Digital Product Analytics & User Conversion Intelligence

**Author:** Klent Paraiso · [LinkedIn](https://linkedin.com/in/klentparaiso)

## Overview
This project studies how visitors to an online store browse, buy and come back. It uses three months of real (but
anonymised and partly scrambled) website data from Google's merchandise store: 4.3 million recorded actions such as page
views, add-to-cart clicks and purchases. The goal is to show where the store loses potential buyers and which fixes
should come first.

## Business problem and objectives
Most visitors leave without buying. Before spending on marketing or redesigns, a business needs to know where people drop
out and whether its reports can be trusted. This project answers four questions:

1. At which step (viewing a product, adding to cart, checkout, purchase) does the store lose the most shoppers, and does
   it differ between desktop and mobile?
2. Do standard reports, which judge each visit on its own, understate sales or credit the wrong marketing channels?
3. How many new visitors come back, and how valuable are repeat buyers?
4. Which actions should come first, and how should success be measured?

## Headline results
Period: 1 November 2020 to 31 January 2021. Every figure comes from queries that were run and cross-checked
([validation record](reports/validation_and_testing.md)).

| Measure | Result |
|---|---:|
| Recorded actions (events) | 4,295,584 |
| Website visits (sessions) | 360,129 |
| Visitors (devices or browsers) | 270,154 |
| Valid orders | 4,436 |
| Revenue from valid orders | $306,678 |
| Average order value | $69.13 |
| Visits that end in a purchase | 1.12% |
| Visitors who buy | 1.37% |
| Product-page visits that add to cart | 19.7% |
| Checkouts completed (view → cart → checkout in one visit) | 52.3% |
| Shoppers who buy within 7 days of first viewing a product | 3.76% |
| Buyers who complete the purchase on a later visit | 37.2% |
| New visitors who return within their first week | 7.86% |
| Repeat buyers (their share of revenue) | 11.8% (24.7%) |

"Valid orders" exclude invalid, duplicate or conflicting transaction records. Exact definitions are in
[KPI definitions](docs/cleaning_and_kpis.md#kpi-definitions).

## Key findings
| # | Finding | Evidence | What it means for the business |
|---|---|---|---|
| 1 | The product page is the biggest leak | Only 19.7% of 77,020 product-page visits add to cart, on desktop and mobile alike | The page itself needs work, not one device |
| 2 | Visit-by-visit reports understate sales | 37.2% of buyers (788 of 2,119) complete the purchase on a later visit | Many "abandoned" visits are delayed purchases worth recovering |
| 3 | Checkout loses most people before shipping | 57.6% of 5,416 checkout visits reach the shipping step; purchases (52.3%) exceed payment-step visits (45.0%), so some steps are not tracked | Show costs earlier and fix event tracking |
| 4 | Marketing channel reports are unreliable | 59.9% of "Referral" revenue ($99,900) comes from the store's own websites; 28.3% of visits have an unknown source | Do not move marketing budget on these reports yet |
| 5 | Sales depend on the holidays | December produced 51.5% of revenue; visit conversion fell from 1.52% (Dec) to 0.71% (Jan); average order value fell from $74.00 (Nov) to $63.51 (Jan) | January needs its own demand plan |
| 6 | Few new visitors return | 4.40% return the next day; 7.86% return at some point in their first week. Late-December visitors return least | Engage new visitors in their first week |
| 7 | Repeat buyers matter, but some are split orders | 11.8% of buyers produce 24.7% of revenue, but 57% of second orders come within 24 hours | Separate split orders before building loyalty targets |

## Recommendations
In priority order. Each needs testing before full rollout, because these results show patterns, not proven causes.

| Priority | Action | Success measure |
|---|---|---|
| 1 | Fix measurement: stop the store's own sites counting as referrals, tag campaign links consistently, and audit checkout tracking | Self-referral revenue near 0%; fewer unknown-source visits |
| 2 | Test product-page changes: clearer price and shipping information, more visible add-to-cart button | Share of product-page visits that add to cart |
| 3 | Show shipping costs earlier and send reminders within 7 days of an abandoned checkout | Checkout-to-shipping rate; 7-day purchase rate |
| 4 | Report the 7-day shopper funnel next to the visit-based funnel | 7-day purchase rate as a main KPI |
| 5 | Run a first-week programme for new visitors and plan January demand | First-week return rate by first-visit week; January conversion |
| 6 | Build a repeat-purchase programme once split orders are identified | 30-day repeat rate on genuine orders |

The full reasoning, evidence and limitations are in the **[business case study](reports/case_study.md)**.

## Dashboard
A four-page Power BI dashboard: **Executive Overview**, **Conversion & Checkout**, **Acquisition & Engagement**, and
**Retention & Customer Behavior**. Users can filter by date, device and channel. Panels marked *fixed period* summarise
the whole three months and do not change with filters.

Screenshots and charts are not published here, because Google's terms for this dataset do not explicitly allow sharing
material derived from it (see [data rights](#data-limitations-licensing-and-ai-assistance)). The dashboard can be rebuilt
locally; page contents and testing steps are in the [dashboard guide](dashboard/README.md).

## Methodology and technology
1. **Clean:** raw events were cleaned in Google BigQuery (a cloud data warehouse). Visits, visitors and orders were counted
   separately, and duplicate or invalid orders were removed.
2. **Model:** reporting tables were built with SQL, including step-by-step funnels that follow each visit or shopper in
   order, rather than adding up page counts.
3. **Analyse:** Python (pandas) calculated rates, checked totals and produced charts. Return rates are measured only for
   visitors whose first visit was observed, and only over periods fully covered by the data.
4. **Report:** a Power BI dashboard, generated from code and checked automatically against the SQL results.

**Tools:** BigQuery (SQL, free Sandbox tier) · Python (pandas, matplotlib) · Power BI · Git/GitHub

## Documentation and reproduction
| Document | Contents |
|---|---|
| [Business case study](reports/case_study.md) | Evidence, priorities and limitations for decision-makers |
| [EDA findings](reports/04_eda_findings.md) | Detailed analysis with denominators |
| [Validation and testing](reports/validation_and_testing.md) | Automated checks and manual dashboard tests |
| [Architecture and reproduction](docs/reproduction.md) | Data pipeline, repository layout and step-by-step rebuild |
| [Data source](docs/data_source.md) · [KPI definitions](docs/cleaning_and_kpis.md) · [Data model](docs/data_model.md) | Technical reference |
| [Dashboard guide](dashboard/README.md) | Opening, refreshing and testing the Power BI project |
| Phase reports: [profiling](reports/01_profiling_report.md) · [cleaning](reports/02_cleaning_report.md) · [modelling](reports/03_modeling_report.md) | Earlier project stages |

## Data limitations, licensing and AI assistance
**Limitations**
- The data is Google's **obfuscated** sample: values are realistic but altered, so figures show patterns, not the store's
  real performance. Some totals do not fully reconcile (for example, more purchases than payment steps).
- A "visitor" is a device or browser, not a person, so people using several devices are counted more than once and
  return rates are understated.
- Three holiday-heavy months cannot separate seasonal effects from longer-term trends.
- The results are associations, not proven causes. Full list: [data limitations](docs/data_source.md#limitations).

**Privacy and data rights**
- Raw and visitor-level data stay in BigQuery. This repository contains code, SQL and documentation only. Data tables,
  charts and screenshots built from the dataset are kept private, because no official Google page states terms for
  redistributing it ([sources and decision](docs/data_source.md#publication-permissions)). The documentation quotes
  summary statistics with attribution to Google's public dataset.
- Original code and documentation: [MIT License](LICENSE). The licence does not cover the dataset or data derived from
  it. Google, Google Analytics and Power BI are trademarks of their respective owners.

**AI assistance**
Built with Claude Code (Anthropic) under the author's direction. The AI drafted the SQL, Python, Power BI generator and
documentation. The author:
- ran every BigQuery query;
- tested the dashboard in Power BI Desktop;
- reviewed the output.

Every reported number comes from executed queries or from scripts run on their outputs. Automated and manual checks are
recorded separately in the [validation record](reports/validation_and_testing.md).
