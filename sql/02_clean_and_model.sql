/* =============================================================================
   02_clean_and_model.sql
   raw -> clean -> mart

   clean.sales_lines : typed, de-duplicated rows with flags (nothing deleted
                       except exact duplicates, so every exclusion is traceable)
   mart.*            : star schema used by the KPI queries, Power BI and Excel
                       fact_sales, fact_returns, dim_product, dim_customer, dim_date
============================================================================= */
USE RetailAnalytics;
GO
SET NOCOUNT ON;

/* ---------- clean.sales_lines -------------------------------------------- */
DROP TABLE IF EXISTS clean.sales_lines;

WITH typed AS (
    SELECT
        invoice,
        stock_code,
        NULLIF(LTRIM(RTRIM(description)), '')       AS description,
        CAST(quantity AS INT)                        AS quantity,
        CAST(price AS DECIMAL(12,3))                 AS unit_price,
        CAST(invoice_date AS DATETIME2(0))           AS invoice_datetime,
        customer_id,
        country,
        source_sheet,
        ROW_NUMBER() OVER (
            PARTITION BY invoice, stock_code, description, quantity,
                         invoice_date, price, customer_id, country
            ORDER BY source_sheet)                   AS dup_rank
    FROM raw.online_retail
)
SELECT
    IDENTITY(INT, 1, 1)                              AS line_id,
    invoice,
    stock_code,
    description,
    quantity,
    unit_price,
    CAST(quantity * unit_price AS DECIMAL(14,2))     AS line_value,
    invoice_datetime,
    CAST(invoice_datetime AS DATE)                   AS invoice_date,
    customer_id,
    country,
    source_sheet,
    CAST(CASE WHEN invoice LIKE 'C%' THEN 1 ELSE 0 END AS BIT) AS is_cancellation,
    CAST(CASE WHEN stock_code IN ('POST','DOT','M','C2','D','S','B','BANK CHARGES',
                                  'AMAZONFEE','CRUK')
                OR stock_code LIKE 'ADJUST%'
                OR stock_code LIKE 'TEST%'
                OR stock_code LIKE 'gift[_]%'
                OR invoice LIKE 'A%'
              THEN 1 ELSE 0 END AS BIT)              AS is_non_product,
    CAST(CASE WHEN invoice NOT LIKE 'C%'
               AND (quantity <= 0 OR unit_price <= 0)
              THEN 1 ELSE 0 END AS BIT)              AS is_invalid_sale
INTO clean.sales_lines
FROM typed
WHERE dup_rank = 1;

ALTER TABLE clean.sales_lines ADD CONSTRAINT pk_sales_lines PRIMARY KEY (line_id);
CREATE INDEX ix_sales_lines_date ON clean.sales_lines (invoice_date) INCLUDE (line_value, customer_id);
CREATE INDEX ix_sales_lines_match ON clean.sales_lines (customer_id, stock_code, invoice_date);
GO

/* ---------- Same-day order reversals -------------------------------------
   A sale line and a cancellation line with the same customer, product,
   quantity, price and day are an order-entry correction, not a real sale
   followed by a real return. Counting both inflates revenue AND returns
   (e.g. 74,215 storage jars ordered and cancelled on 18 Jan 2011).
   Both sides of the pair are flagged and excluded from the facts.
--------------------------------------------------------------------------- */
ALTER TABLE clean.sales_lines ADD is_same_day_reversal BIT NOT NULL
    CONSTRAINT df_same_day_reversal DEFAULT 0;
GO
UPDATE s
SET    is_same_day_reversal = 1
FROM   clean.sales_lines s
WHERE  s.is_non_product = 0
  AND  s.customer_id IS NOT NULL
  AND  EXISTS (SELECT 1
               FROM clean.sales_lines c
               WHERE c.customer_id  = s.customer_id
                 AND c.stock_code   = s.stock_code
                 AND c.invoice_date = s.invoice_date
                 AND c.unit_price   = s.unit_price
                 AND c.quantity     = -s.quantity       -- opposite sign
                 AND c.is_cancellation <> s.is_cancellation);

INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Same-day order reversals (sale + identical cancellation)',
       COUNT(*),
       100.0 * COUNT(*) / (SELECT COUNT(*) FROM raw.online_retail),
       'High',
       'Exclude both lines from sales and returns (order-entry corrections, GBP '
         + FORMAT(SUM(CASE WHEN is_cancellation = 0 THEN line_value END), 'N0')
         + ' of sales)'
FROM clean.sales_lines
WHERE is_same_day_reversal = 1;
GO

/* ---------- mart.fact_sales: valid product sales only --------------------- */
CREATE OR ALTER VIEW mart.fact_sales AS
SELECT line_id, invoice, stock_code, customer_id, country,
       invoice_datetime, invoice_date, quantity, unit_price,
       line_value AS revenue
FROM clean.sales_lines
WHERE is_cancellation      = 0
  AND is_non_product       = 0
  AND is_invalid_sale      = 0
  AND is_same_day_reversal = 0;
GO

/* ---------- mart.fact_returns: cancelled product lines -------------------- */
CREATE OR ALTER VIEW mart.fact_returns AS
SELECT line_id, invoice, stock_code, customer_id, country,
       invoice_datetime, invoice_date,
       -quantity   AS returned_qty,          -- stored as positive numbers
       -line_value AS returned_value
FROM clean.sales_lines
WHERE is_cancellation      = 1
  AND is_non_product       = 0
  AND is_same_day_reversal = 0;
GO

/* ---------- mart.dim_product: one row per stock code ----------------------- */
CREATE OR ALTER VIEW mart.dim_product AS
WITH d AS (
    SELECT stock_code, description,
           ROW_NUMBER() OVER (PARTITION BY stock_code
                              ORDER BY COUNT(*) DESC, description) AS rn
    FROM clean.sales_lines
    WHERE description IS NOT NULL
    GROUP BY stock_code, description
)
SELECT s.stock_code,
       COALESCE(d.description, '(no description)') AS product_name,
       MIN(s.invoice_date)                         AS first_sold,
       MAX(s.invoice_date)                         AS last_sold
FROM mart.fact_sales s
LEFT JOIN d ON d.stock_code = s.stock_code AND d.rn = 1
GROUP BY s.stock_code, d.description;
GO

/* ---------- mart.dim_customer: one row per known customer ------------------ */
CREATE OR ALTER VIEW mart.dim_customer AS
WITH c AS (
    SELECT customer_id, country,
           ROW_NUMBER() OVER (PARTITION BY customer_id
                              ORDER BY SUM(revenue) DESC) AS rn
    FROM mart.fact_sales
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id, country
)
SELECT f.customer_id,
       c.country                               AS main_country,
       MIN(f.invoice_date)                     AS first_purchase_date,
       DATEFROMPARTS(YEAR(MIN(f.invoice_date)),
                     MONTH(MIN(f.invoice_date)), 1) AS cohort_month,
       COUNT(DISTINCT f.invoice)               AS lifetime_orders,
       SUM(f.revenue)                          AS lifetime_revenue
FROM mart.fact_sales f
JOIN c ON c.customer_id = f.customer_id AND c.rn = 1
GROUP BY f.customer_id, c.country;
GO

/* ---------- mart.dim_date: calendar table ---------------------------------- */
DROP TABLE IF EXISTS mart.dim_date;
WITH n AS (
    SELECT TOP (DATEDIFF(DAY, '2009-12-01', '2011-12-31') + 1)
           ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS i
    FROM sys.all_objects a CROSS JOIN sys.all_objects b
)
SELECT CAST(DATEADD(DAY, i, '2009-12-01') AS DATE)                  AS [date],
       YEAR(DATEADD(DAY, i, '2009-12-01'))                           AS [year],
       MONTH(DATEADD(DAY, i, '2009-12-01'))                          AS month_num,
       FORMAT(DATEADD(DAY, i, '2009-12-01'), 'yyyy-MM')              AS year_month,
       DATEPART(QUARTER, DATEADD(DAY, i, '2009-12-01'))              AS [quarter],
       DATENAME(WEEKDAY, DATEADD(DAY, i, '2009-12-01'))              AS weekday_name,
       (DATEPART(WEEKDAY, DATEADD(DAY, i, '2009-12-01')) + @@DATEFIRST - 2) % 7 + 1
                                                                     AS weekday_num  -- 1 = Monday
INTO mart.dim_date
FROM n;
ALTER TABLE mart.dim_date ALTER COLUMN [date] DATE NOT NULL;
ALTER TABLE mart.dim_date ADD CONSTRAINT pk_dim_date PRIMARY KEY ([date]);
GO

/* ---------- Reconciliation: every raw row is accounted for ---------------- */
SELECT 'raw rows'                         AS step, COUNT(*) AS [rows] FROM raw.online_retail
UNION ALL SELECT 'after de-duplication',  COUNT(*) FROM clean.sales_lines
UNION ALL SELECT 'valid product sales',   COUNT(*) FROM mart.fact_sales
UNION ALL SELECT 'product returns',       COUNT(*) FROM mart.fact_returns
UNION ALL SELECT 'non-product lines',     COUNT(*) FROM clean.sales_lines WHERE is_non_product = 1
UNION ALL SELECT 'invalid sales (qty/price <= 0)',
                 COUNT(*) FROM clean.sales_lines WHERE is_invalid_sale = 1 AND is_non_product = 0
UNION ALL SELECT 'same-day reversals (both sides)',
                 COUNT(*) FROM clean.sales_lines WHERE is_same_day_reversal = 1;
GO
