# Power BI dashboard

Two pages built on the clean `sales` and `returns` tables in SQL Server.

![Overview page](../images/powerbi_overview.jpg)

![Products and countries page](../images/powerbi_products_countries.jpg)

## Files

- `Retail_Sales.pbix`: the dashboard. Open it in Power BI Desktop.
- `Retail_Sales.pbip`, `Retail_Sales.Report/`, `Retail_Sales.SemanticModel/`: the same report saved
  as a Power BI project, so the model and measures can be read as text (TMDL) and tracked in git.

## Model

- `sales` and `returns`: loaded from SQL Server (`localhost\SQLEXPRESS`, database `OnlineRetail`), Import mode.
- `Calendar`: one row per day from 1 Dec 2009 to 9 Dec 2011 (the last day of data), marked as date table.
  Ending on 9 Dec means "last year" for Dec 2011 is 1–9 Dec 2010, a fair comparison.
- `Country`: one row per country, so a single country slicer filters both sales and returns.
- Relationships: `Calendar` → `sales`/`returns` on date, `Country` → `sales`/`returns` on country.

## Measures

```DAX
Revenue = SUM ( sales[line_revenue] )
Orders = DISTINCTCOUNT ( sales[invoice] )
Avg Order Value = DIVIDE ( [Revenue], [Orders] )
Customers = DISTINCTCOUNTNOBLANK ( sales[customer_id] )
Revenue LY = CALCULATE ( [Revenue], SAMEPERIODLASTYEAR ( 'Calendar'[Date] ) )
YoY % = DIVIDE ( [Revenue] - [Revenue LY], [Revenue LY] )
Returned Value = SUM ( returns[returned_value] )
Return Rate % = DIVIDE ( [Returned Value], [Revenue] )
UK Share % = DIVIDE ( CALCULATE ( [Revenue], Country[Country] = "United Kingdom" ), CALCULATE ( [Revenue], ALL ( Country ) ) )
```

`Customers` skips blank customer IDs (23% of lines have none).

## Pages

1. **Overview:** Revenue, Orders, Avg Order Value, Customers and Return Rate cards; monthly revenue vs
   the same month last year; country slicer.
2. **Products & countries:** top 10 products by revenue, UK share of revenue, top 10 export markets
   outside the UK (the UK is 85% of revenue, so it would hide everything else).

## Checks

I checked the dashboard totals against SQL: revenue £19,398,208, 39,514 orders, 5,852 customers,
return rate 2.4%, UK share 85.3%. All match.
