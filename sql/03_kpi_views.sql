/* =============================================================================
   03_kpi_views.sql
   Reusable KPI views on top of the star schema. R, Excel and Power BI all read
   these views, so every report uses the same KPI definitions.

   KPI definitions
     Revenue          = SUM(quantity * unit_price) on valid product sales
     Orders           = distinct invoices
     AOV              = revenue / orders
     Active customers = distinct known customer IDs with >= 1 order in the period
     Return rate      = returned value / gross product revenue
   Reporting period: full months only, Dec 2009 - Nov 2011
   (Dec 2011 stops on the 9th, so it is excluded from trend KPIs).
============================================================================= */
USE RetailAnalytics;
GO

/* 1. Monthly KPIs with month-over-month and year-over-year growth ---------- */
CREATE OR ALTER VIEW mart.kpi_monthly AS
WITH m AS (
    SELECT DATEFROMPARTS(YEAR(invoice_date), MONTH(invoice_date), 1) AS month_start,
           SUM(revenue)                AS revenue,
           COUNT(DISTINCT invoice)     AS orders,
           COUNT(DISTINCT customer_id) AS active_customers,
           SUM(quantity)               AS units
    FROM mart.fact_sales
    WHERE invoice_date < '2011-12-01'
    GROUP BY DATEFROMPARTS(YEAR(invoice_date), MONTH(invoice_date), 1)
),
r AS (
    SELECT DATEFROMPARTS(YEAR(invoice_date), MONTH(invoice_date), 1) AS month_start,
           SUM(returned_value) AS returned_value
    FROM mart.fact_returns
    GROUP BY DATEFROMPARTS(YEAR(invoice_date), MONTH(invoice_date), 1)
)
SELECT m.month_start,
       m.revenue,
       m.orders,
       m.active_customers,
       m.units,
       CAST(m.revenue / m.orders AS DECIMAL(10,2))                         AS aov,
       CAST(100.0 * (m.revenue - LAG(m.revenue, 1)  OVER (ORDER BY m.month_start))
                   / LAG(m.revenue, 1)  OVER (ORDER BY m.month_start) AS DECIMAL(6,1)) AS mom_growth_pct,
       CAST(100.0 * (m.revenue - LAG(m.revenue, 12) OVER (ORDER BY m.month_start))
                   / LAG(m.revenue, 12) OVER (ORDER BY m.month_start) AS DECIMAL(6,1)) AS yoy_growth_pct,
       COALESCE(r.returned_value, 0)                                       AS returned_value,
       CAST(100.0 * COALESCE(r.returned_value, 0) / m.revenue AS DECIMAL(5,2)) AS return_rate_pct
FROM m
LEFT JOIN r ON r.month_start = m.month_start;
GO

/* 2. Revenue by country, with share of total and rank ---------------------- */
CREATE OR ALTER VIEW mart.kpi_country AS
SELECT country,
       SUM(revenue)                                             AS revenue,
       COUNT(DISTINCT invoice)                                  AS orders,
       COUNT(DISTINCT customer_id)                              AS customers,
       CAST(100.0 * SUM(revenue) / SUM(SUM(revenue)) OVER () AS DECIMAL(5,2)) AS revenue_share_pct,
       RANK() OVER (ORDER BY SUM(revenue) DESC)                 AS revenue_rank
FROM mart.fact_sales
WHERE invoice_date < '2011-12-01'
GROUP BY country;
GO

/* 3. Product Pareto (ABC classification) ----------------------------------- */
CREATE OR ALTER VIEW mart.kpi_product_abc AS
WITH p AS (
    SELECT stock_code, SUM(revenue) AS revenue, SUM(quantity) AS units
    FROM mart.fact_sales
    WHERE invoice_date < '2011-12-01'
    GROUP BY stock_code
),
c AS (
    SELECT p.*,
           ROW_NUMBER() OVER (ORDER BY revenue DESC)                       AS revenue_rank,
           COUNT(*)     OVER ()                                            AS n_products,
           100.0 * SUM(revenue) OVER (ORDER BY revenue DESC, stock_code
                                      ROWS UNBOUNDED PRECEDING)
                 / SUM(revenue) OVER ()                                    AS cum_revenue_pct
    FROM p
)
SELECT c.stock_code, d.product_name, c.revenue, c.units, c.revenue_rank,
       CAST(100.0 * c.revenue_rank / c.n_products AS DECIMAL(5,2))         AS cum_product_pct,
       CAST(c.cum_revenue_pct AS DECIMAL(5,2))                             AS cum_revenue_pct,
       CASE WHEN c.cum_revenue_pct <= 80 THEN 'A'
            WHEN c.cum_revenue_pct <= 95 THEN 'B'
            ELSE 'C' END                                                   AS abc_class
FROM c
JOIN mart.dim_product d ON d.stock_code = c.stock_code;
GO

/* 4. Customer cohort retention -------------------------------------------- */
-- For each first-purchase month (cohort): what % of customers bought again
-- N months later. Classic retention triangle.
CREATE OR ALTER VIEW mart.kpi_cohort_retention AS
WITH activity AS (
    SELECT DISTINCT f.customer_id,
           c.cohort_month,
           DATEFROMPARTS(YEAR(f.invoice_date), MONTH(f.invoice_date), 1) AS active_month
    FROM mart.fact_sales f
    JOIN mart.dim_customer c ON c.customer_id = f.customer_id
    WHERE f.invoice_date < '2011-12-01'
),
cohort_size AS (
    SELECT cohort_month, COUNT(DISTINCT customer_id) AS cohort_customers
    FROM activity GROUP BY cohort_month
)
SELECT a.cohort_month,
       DATEDIFF(MONTH, a.cohort_month, a.active_month)          AS months_since_first,
       s.cohort_customers,
       COUNT(DISTINCT a.customer_id)                            AS active_customers,
       CAST(100.0 * COUNT(DISTINCT a.customer_id) / s.cohort_customers AS DECIMAL(5,1)) AS retention_pct
FROM activity a
JOIN cohort_size s ON s.cohort_month = a.cohort_month
GROUP BY a.cohort_month, DATEDIFF(MONTH, a.cohort_month, a.active_month), s.cohort_customers;
GO

/* 5. New vs returning customer revenue by month ---------------------------- */
CREATE OR ALTER VIEW mart.kpi_new_vs_returning AS
SELECT DATEFROMPARTS(YEAR(f.invoice_date), MONTH(f.invoice_date), 1) AS month_start,
       CASE WHEN DATEFROMPARTS(YEAR(f.invoice_date), MONTH(f.invoice_date), 1) = c.cohort_month
            THEN 'New' ELSE 'Returning' END                          AS customer_type,
       COUNT(DISTINCT f.customer_id)                                 AS customers,
       SUM(f.revenue)                                                AS revenue
FROM mart.fact_sales f
JOIN mart.dim_customer c ON c.customer_id = f.customer_id
WHERE f.invoice_date < '2011-12-01'
GROUP BY DATEFROMPARTS(YEAR(f.invoice_date), MONTH(f.invoice_date), 1),
         CASE WHEN DATEFROMPARTS(YEAR(f.invoice_date), MONTH(f.invoice_date), 1) = c.cohort_month
              THEN 'New' ELSE 'Returning' END;
GO

/* 6. When do orders arrive? (weekday x hour) -------------------------------- */
CREATE OR ALTER VIEW mart.kpi_weekday_hour AS
SELECT d.weekday_num, d.weekday_name,
       DATEPART(HOUR, f.invoice_datetime) AS order_hour,
       COUNT(DISTINCT f.invoice)          AS orders,
       SUM(f.revenue)                     AS revenue
FROM mart.fact_sales f
JOIN mart.dim_date d ON d.[date] = f.invoice_date
WHERE f.invoice_date < '2011-12-01'
GROUP BY d.weekday_num, d.weekday_name, DATEPART(HOUR, f.invoice_datetime);
GO

/* 7. Most-returned products (by value) ------------------------------------- */
CREATE OR ALTER VIEW mart.kpi_top_returns AS
WITH s AS (SELECT stock_code, SUM(revenue) AS sold_value FROM mart.fact_sales GROUP BY stock_code),
     r AS (SELECT stock_code, SUM(returned_value) AS returned_value,
                  COUNT(DISTINCT invoice) AS return_invoices
           FROM mart.fact_returns GROUP BY stock_code)
SELECT r.stock_code, d.product_name, r.returned_value, r.return_invoices, s.sold_value,
       CAST(100.0 * r.returned_value / NULLIF(s.sold_value, 0) AS DECIMAL(7,1)) AS return_rate_pct
FROM r
LEFT JOIN s ON s.stock_code = r.stock_code
LEFT JOIN mart.dim_product d ON d.stock_code = r.stock_code;
GO

/* ---------- Headline numbers --------------------------------------------- */
SELECT 'Revenue Dec09-Nov10' AS metric, SUM(revenue) AS value FROM mart.kpi_monthly WHERE month_start <  '2010-12-01'
UNION ALL
SELECT 'Revenue Dec10-Nov11',           SUM(revenue)          FROM mart.kpi_monthly WHERE month_start >= '2010-12-01'
UNION ALL
SELECT 'Products in class A (80% of revenue)', COUNT(*)       FROM mart.kpi_product_abc WHERE abc_class = 'A'
UNION ALL
SELECT 'Products total',                COUNT(*)              FROM mart.kpi_product_abc;
GO
