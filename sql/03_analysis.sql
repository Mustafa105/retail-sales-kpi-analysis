-- 03_analysis.sql
-- Business questions, answered with the clean tables from 02_data_cleaning.sql.
-- I saved the results of queries 1, 2, 4 and 5 as CSV in outputs/ for the charts.

USE OnlineRetail;
GO

---------------------------------------------------------------
-- Q1. How is revenue developing month by month, and vs last year?
---------------------------------------------------------------
WITH monthly AS (
    SELECT
        DATEFROMPARTS(YEAR(order_date), MONTH(order_date), 1) AS month,
        SUM(revenue)              AS revenue,
        COUNT(DISTINCT invoice)   AS orders
    FROM sales
    GROUP BY DATEFROMPARTS(YEAR(order_date), MONTH(order_date), 1)
)
SELECT
    month,
    revenue,
    orders,
    revenue / orders                       AS avg_order_value,
    LAG(revenue, 12) OVER (ORDER BY month) AS revenue_last_year,
    (revenue - LAG(revenue, 12) OVER (ORDER BY month))
        / LAG(revenue, 12) OVER (ORDER BY month) * 100 AS yoy_growth_pct
FROM monthly
ORDER BY month;

-- Full-year view. Dec 2011 only has 9 days, so I compare Jan-Nov of both years.
SELECT
    YEAR(order_date) AS year,
    SUM(revenue)     AS revenue_jan_nov
FROM sales
WHERE YEAR(order_date) IN (2010, 2011) AND MONTH(order_date) <= 11
GROUP BY YEAR(order_date);

---------------------------------------------------------------
-- Q2. Which countries bring the revenue?
---------------------------------------------------------------
SELECT TOP 10
    country,
    SUM(revenue)                                       AS revenue,
    COUNT(DISTINCT customer_id)                        AS customers,
    SUM(revenue) * 100.0 / SUM(SUM(revenue)) OVER ()   AS share_pct
FROM sales
GROUP BY country
ORDER BY revenue DESC;

---------------------------------------------------------------
-- Q3. Which products matter most?
---------------------------------------------------------------
-- Top 10 products by revenue
SELECT TOP 10
    stock_code,
    MAX(description) AS description,
    SUM(revenue)     AS revenue,
    SUM(quantity)    AS units
FROM sales
GROUP BY stock_code
ORDER BY revenue DESC;

-- How many products make 80% of revenue? (running total)
WITH product_revenue AS (
    SELECT stock_code, SUM(revenue) AS revenue
    FROM sales
    GROUP BY stock_code
),
running AS (
    SELECT
        stock_code,
        revenue,
        SUM(revenue) OVER (ORDER BY revenue DESC ROWS UNBOUNDED PRECEDING)
            * 100.0 / SUM(revenue) OVER () AS cumulative_pct
    FROM product_revenue
)
SELECT
    COUNT(*)                                                AS total_products,
    SUM(CASE WHEN cumulative_pct <= 80 THEN 1 ELSE 0 END)   AS products_for_80pct
FROM running;

---------------------------------------------------------------
-- Q4. Are customers coming back? (new vs returning each month)
---------------------------------------------------------------
-- Only rows with a customer ID. "New" = first month the customer appears in the data.
-- Note: the data starts in Dec 2009, so almost everyone looks "new" in the first months.
WITH first_order AS (
    SELECT customer_id, MIN(order_date) AS first_date
    FROM sales
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
),
customer_month AS (
    SELECT DISTINCT
        s.customer_id,
        DATEFROMPARTS(YEAR(s.order_date), MONTH(s.order_date), 1) AS month,
        DATEFROMPARTS(YEAR(f.first_date), MONTH(f.first_date), 1) AS first_month
    FROM sales s
    JOIN first_order f ON s.customer_id = f.customer_id
)
SELECT
    month,
    SUM(CASE WHEN month = first_month THEN 1 ELSE 0 END)  AS new_customers,
    SUM(CASE WHEN month > first_month THEN 1 ELSE 0 END)  AS returning_customers
FROM customer_month
GROUP BY month
ORDER BY month;

-- Revenue in 2011 from customers who already bought in 2010
WITH customers_2010 AS (
    SELECT DISTINCT customer_id FROM sales WHERE YEAR(order_date) = 2010
)
SELECT
    CASE WHEN c.customer_id IS NOT NULL THEN 'bought in 2010 too' ELSE 'new in 2011' END AS customer_type,
    COUNT(DISTINCT s.customer_id) AS customers,
    SUM(s.revenue)                AS revenue_2011
FROM sales s
LEFT JOIN customers_2010 c ON s.customer_id = c.customer_id
WHERE YEAR(s.order_date) = 2011 AND s.customer_id IS NOT NULL
GROUP BY CASE WHEN c.customer_id IS NOT NULL THEN 'bought in 2010 too' ELSE 'new in 2011' END;

---------------------------------------------------------------
-- Q5. How much gets returned?
---------------------------------------------------------------
WITH s AS (
    SELECT DATEFROMPARTS(YEAR(order_date), MONTH(order_date), 1) AS month, SUM(revenue) AS revenue
    FROM sales GROUP BY DATEFROMPARTS(YEAR(order_date), MONTH(order_date), 1)
),
r AS (
    SELECT DATEFROMPARTS(YEAR(return_date), MONTH(return_date), 1) AS month, SUM(returned_value) AS returned
    FROM returns GROUP BY DATEFROMPARTS(YEAR(return_date), MONTH(return_date), 1)
)
SELECT
    s.month,
    s.revenue,
    ISNULL(r.returned, 0)                      AS returned_value,
    ISNULL(r.returned, 0) * 100 / s.revenue    AS return_rate_pct
FROM s
LEFT JOIN r ON s.month = r.month
ORDER BY s.month;

-- Biggest returns: are the spikes one customer or many?
SELECT TOP 10
    invoice, return_date, customer_id, country,
    SUM(returned_value) AS returned_value
FROM returns
GROUP BY invoice, return_date, customer_id, country
ORDER BY returned_value DESC;

---------------------------------------------------------------
-- Q6. When do customers order? (day of week)
---------------------------------------------------------------
SELECT
    DATENAME(WEEKDAY, order_date) AS weekday,
    COUNT(DISTINCT invoice)       AS orders
FROM sales
GROUP BY DATENAME(WEEKDAY, order_date), DATEPART(WEEKDAY, order_date)
ORDER BY DATEPART(WEEKDAY, order_date);
