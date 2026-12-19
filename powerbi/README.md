# Power BI dashboard

Five pages that look at the same sales from different angles: time, products, markets, customers
and returns. Built on the clean `sales` and `returns` tables in SQL Server
(`localhost\SQLEXPRESS`, database `OnlineRetail`). Every page has a Year and a Country filter.

| Page | What it answers |
|---|---|
| Overview | Headline KPIs, year-on-year change, monthly trend vs last year, UK vs export, new vs returning revenue |
| Time patterns | Seasonality by year, month × year table, revenue by weekday, orders by hour |
| Products & markets | Top products by revenue and by units, how concentrated sales are, top export markets, country comparison |
| Customers | New vs returning revenue by month, repeat rate, customer segments by number of orders, top customers |
| Returns | Return rate by month, most returned products, return rate in the biggest markets |

![Overview](../images/powerbi_overview.jpg)
![Time patterns](../images/powerbi_time_patterns.jpg)
![Products and markets](../images/powerbi_products_countries.jpg)
![Customers](../images/powerbi_customers.jpg)
![Returns](../images/powerbi_returns.jpg)

## What the dashboard shows

- **Growth is flat:** 2011 revenue is +2.4% vs the same dates in 2010 (1 Jan – 9 Dec).
- **Very seasonal:** Sep–Nov is 36% of the year's revenue (2010); November is the peak month.
- **When people order:** Thursday is the strongest day, there is almost no trading on Saturday,
  and orders peak around 12:00.
- **Long tail of products:** the top 10 products are only 7.6% of revenue.
- **UK-heavy:** 85% of revenue is UK. EIRE is the biggest export market but comes from only 3 customers.
- **Loyal wholesale customers:** 72% of known customers ordered more than once, and the 961 customers
  with 10+ orders bring 68% of known-customer revenue. An average order has 279 units.
- **Returns are low (2.4%)** but Spain stands out at 13% of revenue returned.

## Model

Star schema with two fact tables (`sales`, `returns`) and four dimensions:

- `Calendar`: one row per day, 1 Dec 2009 – 9 Dec 2011 (the last day of data), with year, quarter,
  month and weekday. Marked as date table.
- `Country`: one row per country, with Market = UK / Export.
- `Product`: one row per stock code (grouped case-insensitively, because the data has codes like
  `85123A` and `85123a`).
- `Customer`: one row per known customer, with first order date, number of orders and a segment
  (1 order, 2–4, 5–9, 10+).
- `sales[Customer Type]` (calculated column): New if the order is in the customer's first month,
  otherwise Returning; Unknown when there is no customer ID (23% of lines).

## Measures (main ones)

```DAX
Revenue = SUM ( sales[line_revenue] )

-- Same dates one year earlier. Blank when last year is not fully in the data.
-- (SAMEPERIODLASTYEAR would compare 1–9 Dec 2011 with all of Dec 2010.)
Revenue LY =
VAR d1 = MIN ( 'Calendar'[Date] )
VAR d2 = MAX ( 'Calendar'[Date] )
VAR first = CALCULATE ( MIN ( 'Calendar'[Date] ), REMOVEFILTERS ( 'Calendar' ) )
RETURN
    IF ( EDATE ( d1, -12 ) >= first,
        CALCULATE ( [Revenue], REMOVEFILTERS ( 'Calendar' ),
            DATESBETWEEN ( 'Calendar'[Date], EDATE ( d1, -12 ), EDATE ( d2, -12 ) ) ) )

-- Latest year in the selection vs the same dates a year earlier
YoY % =
VAR y = MAX ( 'Calendar'[Year] )
VAR cur = CALCULATE ( [Revenue], 'Calendar'[Year] = y )
VAR prev = CALCULATE ( [Revenue LY], 'Calendar'[Year] = y )
RETURN DIVIDE ( cur - prev, prev )

Orders = DISTINCTCOUNT ( sales[invoice] )
Avg Order Value = DIVIDE ( [Revenue], [Orders] )
Customers = DISTINCTCOUNTNOBLANK ( sales[customer_id] )
Repeat Customer Rate % = DIVIDE ( CALCULATE ( [Customers], Customer[Orders] > 1 ), [Customers] )
Return Rate % = DIVIDE ( [Returned Value], [Revenue] )
Top 10 Products Share % =
DIVIDE ( CALCULATE ( [Revenue], TOPN ( 10, ALL ( Product[Product] ), [Revenue] ) ),
         CALCULATE ( [Revenue], ALL ( Product ) ) )
```

All measures are in `Retail_Sales.SemanticModel/definition/tables/sales.tmdl`, grouped in display folders.

## Files

- `Retail_Sales.pbix`: open in Power BI Desktop and click Refresh.
- `Retail_Sales.pbip`, `Retail_Sales.Report/`, `Retail_Sales.SemanticModel/`: the same report as a
  Power BI project (model in TMDL, visuals in JSON), so changes show up in git.

## Checks

Totals checked against SQL: revenue £19,398,208, 39,514 orders, 5,852 customers, return rate 2.43%,
UK share 85.3%, 2011 vs 2010 same dates +2.4%, repeat rate 72.3%, 10+ order customers 67.6% of
known-customer revenue.
