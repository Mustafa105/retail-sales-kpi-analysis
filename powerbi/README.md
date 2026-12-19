# Power BI dashboard

The dashboard connects directly to the SQL Server views, so it uses the same cleaned data
and KPI definitions as the SQL and R analysis.

> 📌 **Dashboard file and screenshots:** `Retail_Sales_KPI.pbix` and `dashboard_*.png`
> will be added to this folder.

## 1. Connect

*Get Data → SQL Server* → server `localhost\SQLEXPRESS`, database `RetailAnalytics`, mode **Import**.
Load these objects:

| Object | Role |
|---|---|
| `mart.fact_sales` | fact |
| `mart.fact_returns` | fact |
| `mart.dim_product` | dimension |
| `mart.dim_customer` | dimension |
| `mart.dim_date` | dimension (mark as date table on `date`) |

## 2. Relationships (star schema, single direction, many-to-one)

```
fact_sales[stock_code]    → dim_product[stock_code]
fact_sales[customer_id]   → dim_customer[customer_id]
fact_sales[invoice_date]  → dim_date[date]
fact_returns[stock_code]  → dim_product[stock_code]
fact_returns[invoice_date]→ dim_date[date]
```

## 3. DAX measures

See [`measures.dax`](measures.dax). They mirror the SQL KPI definitions in `sql/03_kpi_views.sql`.

## 4. Suggested pages

1. **Executive overview:** KPI cards (Revenue, Orders, AOV, Active customers, Return rate)
   with YoY %, monthly revenue line (this year vs last year), slicer on country.
2. **Products:** ABC table, top 20 products, Pareto chart.
3. **Customers:** new vs returning revenue, cohort retention matrix.
4. **Data quality:** table from `dq.check_results` so users can see what was excluded and why.
