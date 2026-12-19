# Retail Sales Analysis (SQL Server)

At Fridal most of my work was sales reporting: cleaning the data, checking the numbers, and
answering the same questions every month: are we growing, which products and customers matter,
what's going wrong. I can't share that work, so I did a similar analysis on a public dataset.

The data is about 1 million sales lines from a UK online shop that sells gifts and homeware,
mostly to small businesses (Dec 2009 to Dec 2011).

**Tools:** SQL Server for loading, cleaning and the analysis. R for the charts. Power BI for the dashboard ([`powerbi/`](powerbi/)).

![Power BI overview page](images/powerbi_overview.jpg)

## Questions

1. Is revenue growing, and how seasonal is it?
2. Which countries and products bring most of the revenue?
3. Do customers come back?
4. How much gets returned?

## What I found

**Growth is small.** Jan-Nov revenue went from £8.60M in 2010 to £8.78M in 2011 (+2.1%).
The business is very seasonal: Sep-Nov brings about 40% of the year's revenue, so stock for
the best sellers needs to be ready by the end of summer.

![Monthly revenue](images/monthly_revenue.png)

**85% of revenue is from the UK.** Abroad, some markets depend on very few customers: Ireland
is the biggest export market (£623k) and it's only 3 customers. Germany is smaller but has 107
customers, so it's a much safer market.

![Export markets](images/export_markets.png)

**A small part of the range makes most of the money.** 1,040 of the 4,724 products (22%) make
80% of revenue. The top seller is the Regency 3-tier cake stand (£331k).

**Existing customers carry the business.** In 2011, 63% of customers (with an ID) had already
bought in 2010, and they brought 81% of the 2011 revenue. Keeping customers matters more here
than finding new ones.

![New vs returning customers](images/new_vs_returning.png)

**Returns are normally around 2% of revenue.** There are two bad months. May 2010 (5.8%) has
lots of smaller returns, so something more general went wrong. In April 2011 (6.5%) most of the
returns come from a single invoice of £23k, so it's one customer's problem.

![Return rate](images/return_rate.png)

Also: there are almost no orders on Saturdays (30 in two years), and Thursday is the busiest day.

## Data cleaning

The full checks are in [`sql/02_data_cleaning.sql`](sql/02_data_cleaning.sql). The main issues:

| Issue | Rows | What I did |
|---|---:|---|
| Duplicate rows (the two Excel sheets overlap for 1-9 Dec 2010) | 34,335 | removed |
| No customer ID | 243,007 (23%) | kept for revenue, left out of customer analysis |
| Cancelled invoices (start with "C") | 19,494 | moved to a separate `returns` table |
| Negative quantity, not a cancellation (damaged, lost...) | 3,457 | removed |
| Price zero or negative | 6,207 | removed |
| Postage, fees, manual adjustments, vouchers | about 5,900 | removed (not products) |

One thing I only noticed during the analysis: the two biggest "returns" in the data
(£168k and £77k) were huge orders cancelled 12-16 minutes after they were entered. They're
clearly input mistakes, so I removed both the orders and the cancellations. Before that,
Jan and Dec 2011 looked like disaster months for returns.

## Files

```
R/convert_to_csv.R        stacks the two Excel sheets into one file for SQL Server
sql/01_load_data.sql      creates the database and loads the file
sql/02_data_cleaning.sql  checks + clean `sales` and `returns` tables
sql/03_analysis.sql       the queries for each question
R/charts.R                charts from the saved query results (outputs/)
powerbi/                  Power BI dashboard (.pbix + project files)
```

## How to run

1. Download the data (see [`data/README.md`](data/README.md)) and run `R/convert_to_csv.R`.
2. Run the three SQL files in order in SSMS. Change the file path in `01_load_data.sql` first.
3. Save the results of queries Q1, Q2, Q4 and Q5 as CSV in `outputs/`, then run `R/charts.R`.
4. Open `powerbi/Retail_Sales.pbix` in Power BI Desktop and click Refresh (it reads the `sales` and `returns` tables).

## Limitations

- There's no cost data, so I can only look at revenue, not profit.
- 23% of lines have no customer ID, so the customer numbers only cover known customers.

---

Data: Chen, D. (2012). *Online Retail II*. UCI Machine Learning Repository. CC BY 4.0.

I used Claude Code (AI) to help write and debug parts of the code. The questions, the
cleaning decisions and the conclusions are mine, and I checked the numbers against the SQL results.
