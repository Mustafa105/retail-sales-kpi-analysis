# Power BI dashboard

📌 *To do: add `Retail_Sales.pbix` and screenshots here.*

## Setup

1. Get Data → SQL Server → `localhost\SQLEXPRESS`, database `OnlineRetail`, Import.
2. Load the `sales` and `returns` tables.
3. Add a date table (Modeling → New table):
   ```DAX
   Calendar = CALENDAR ( DATE ( 2009, 12, 1 ), DATE ( 2011, 12, 31 ) )
   ```
   Mark it as a date table, then relate `Calendar[Date]` to `sales[order_date]` and `returns[return_date]`.

## Measures

```DAX
Revenue = SUM ( sales[revenue] )
Orders = DISTINCTCOUNT ( sales[invoice] )
Avg Order Value = DIVIDE ( [Revenue], [Orders] )
Customers = DISTINCTCOUNT ( sales[customer_id] )
Revenue LY = CALCULATE ( [Revenue], SAMEPERIODLASTYEAR ( 'Calendar'[Date] ) )
YoY % = DIVIDE ( [Revenue] - [Revenue LY], [Revenue LY] )
Returns = SUM ( returns[returned_value] )
Return Rate % = DIVIDE ( [Returns], [Revenue] )
```

## Pages

1. **Overview:** cards (Revenue, Orders, Avg Order Value, Return Rate), monthly revenue line this year vs last year, country slicer.
2. **Products & countries:** top 10 products, revenue by country (map or bar).
