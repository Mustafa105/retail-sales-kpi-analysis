# Retail Sales KPI Analysis: SQL Server + R

End-to-end commercial analysis of **1.07 million real B2B sales transactions** from a
UK-based wholesaler of giftware and homeware (Dec 2009 – Dec 2011). The work follows the same
workflow I used as a Data Analyst in FMCG: **load → validate → clean → model → KPI reporting →
business recommendations**.

**Tools:** SQL Server (T-SQL: CTEs, window functions, views, star schema) · R (ggplot2, DBI/odbc) · Power BI (model and DAX measures in [`powerbi/`](powerbi/))

---

## Business questions

1. Is the business growing, and how seasonal is it?
2. How concentrated are revenue by market and by product?
3. Do new customers come back?
4. Are returns a problem, and where do they come from?
5. Can the raw data be trusted for reporting, and what had to be fixed first?

## Key findings

| # | Finding | So what? |
|---|---|---|
| 1 | **Revenue is flat: +1.9% year over year** (£9.32M → £9.49M, valid product sales). **Sep–Nov brings 36–37%** of annual revenue in both years. | Growth must come from somewhere new; stock and staffing for A-class products need to be ready by August. |
| 2 | **UK = 85% of revenue.** Abroad, sales depend on very few accounts: **Ireland's £604k comes from 3 customers**. | Key-account risk. Losing the largest Irish customer would cost more than the whole Spanish market. |
| 3 | **1,041 of 4,720 products (22%) generate 80% of revenue** (A class). 2,420 C-class products together make ~5%. | Prioritise availability of A products; review the long tail for range simplification. |
| 4 | A typical 2010 new-customer cohort has only **~17–21% of customers buying in any later month**, while **returning customers bring 91%** of year-2 revenue. | Retention is worth more than acquisition: a win-back campaign for one-time buyers is the cheapest growth lever. |
| 5 | **Returns run at a median 1.75% of revenue.** The two spikes are different: May 2010 = many small returns (broad issue), Apr 2011 = one customer cancelling a large order. | Investigate May 2010 root cause; treat Apr 2011 as an account-level event, not a quality problem. |
| 6 | **Data quality:** 3.2% of rows were exact duplicates (the two source sheets overlap for 1–9 Dec 2010), 22.8% have no customer ID, and **£389k of sales were entered and cancelled the same day**. | Without these fixes, revenue *and* return rate would both have been overstated. |

![Monthly revenue](images/01_monthly_revenue_yoy.png)

![Export markets](images/02_export_markets.png)

![Pareto](images/03_product_pareto.png)

![Cohort retention](images/04_cohort_retention.png)

> **Method note:** the data starts in Dec 2009, so the "2009-12 cohort" also contains
> long-standing customers whose real first order was earlier. Its high retention is a
> data artefact, so the averages above use only the 2010 cohorts.

![Orders by weekday and hour](images/05_orders_weekday_hour.png)

![Return rate](images/06_return_rate.png)

---

## Data-quality checks (before any KPI)

Every check is stored in the table `dq.check_results` with rows affected, severity and the
decision taken. Full output: [`outputs/data_quality_report.csv`](outputs/data_quality_report.csv)

| Check | Rows | % | Decision |
|---|---:|---:|---|
| Exact duplicate rows | 34,335 | 3.22 | Keep first occurrence |
| Overlap between source sheets (1–9 Dec 2010) | 22,523 | 2.11 | Root cause of ~2/3 of duplicates |
| Missing customer ID | 243,007 | 22.77 | Keep for revenue; exclude from customer KPIs |
| Cancellation lines | 19,494 | 1.83 | Reported separately as returns |
| Negative qty, not a cancellation | 3,457 | 0.32 | Excluded (stock write-offs) |
| Zero / negative price | 6,207 | 0.58 | Excluded |
| Non-product codes (postage, fees, adjustments, tests) | 5,911 | 0.55 | Flagged and excluded from product KPIs |
| Same-day order reversals | 3,381 | 0.32 | Both sides excluded (order-entry corrections) |
| + 4 more (types, descriptions, price outliers) | | | see CSV |

**Reconciliation:** every one of the 1,033,036 de-duplicated rows lands in exactly one bucket:
1,001,574 valid sales + 16,317 returns + 5,799 non-product + 5,965 invalid + 3,381 reversals.

## Data model

```
raw.online_retail        (text, exactly as received)
        │  01_data_quality_checks.sql  → dq.check_results
        ▼
clean.sales_lines        (typed, de-duplicated, flagged; nothing silently deleted)
        │  02_clean_and_model.sql
        ▼
mart.fact_sales   mart.fact_returns          ← facts
mart.dim_product  mart.dim_customer  mart.dim_date   ← dimensions
        │  03_kpi_views.sql
        ▼
mart.kpi_monthly · kpi_country · kpi_product_abc · kpi_cohort_retention
mart.kpi_new_vs_returning · kpi_weekday_hour · kpi_top_returns
```

KPI definitions live in one place (the views), so R, Excel and Power BI all report the same numbers.

## Repository structure

```
sql/
  00_setup_and_load.sql      create DB + schemas, BULK INSERT, row-count reconciliation
  01_data_quality_checks.sql 11 profiling checks logged to dq.check_results
  02_clean_and_model.sql     clean layer, reversal detection, star schema, reconciliation
  03_kpi_views.sql           KPI views (growth with LAG, Pareto with running SUM, cohorts)
R/
  01_prepare_raw.R           Excel workbook (2 sheets) → one tab-separated file
  02_kpi_charts.R            reads KPI views via ODBC → charts + CSV outputs
powerbi/                     data model, relationships and DAX measures for the dashboard
images/                      charts used in this README
outputs/                     small KPI tables (CSV)
```

## How to run

1. Download `online_retail_II.xlsx` from the [UCI repository](https://archive.ics.uci.edu/dataset/502/online+retail+ii) into `data/` (not committed, 45 MB).
2. `Rscript R/01_prepare_raw.R data/online_retail_II.xlsx data/online_retail_ii_combined.tsv`
3. Copy the `.tsv` to a folder the SQL Server service can read, then:
   ```
   sqlcmd -S localhost\SQLEXPRESS -E -C -i sql/00_setup_and_load.sql -v DataPath="C:\path\online_retail_ii_combined.tsv"
   sqlcmd -S localhost\SQLEXPRESS -E -C -i sql/01_data_quality_checks.sql
   sqlcmd -S localhost\SQLEXPRESS -E -C -i sql/02_clean_and_model.sql
   sqlcmd -S localhost\SQLEXPRESS -E -C -i sql/03_kpi_views.sql
   ```
4. `Rscript R/02_kpi_charts.R`

Tested on SQL Server 2025 Express and R 4.5.

## Limitations

- Revenue is in GBP at list price; no cost data, so no margin analysis.
- 22.8% of lines have no customer ID, so customer KPIs cover known customers only.
- The source has no product categories; ABC classification is used instead.

---

**Data:** Chen, D. (2012). *Online Retail II* [Dataset]. UCI Machine Learning Repository. CC BY 4.0.
**AI note:** built with an AI-assisted workflow (Claude Code). I framed the business questions,
reviewed the data-quality rules, checked every figure against the SQL output, and wrote the conclusions.
