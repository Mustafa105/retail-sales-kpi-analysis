-- 02_data_cleaning.sql
-- First I look at what's wrong with the data, then I build two clean tables:
--   sales    -> normal sales lines, used for all revenue numbers
--   returns  -> cancelled invoices (start with 'C'), used for the return rate

USE OnlineRetail;
GO

---------------------------------------------------------------
-- 1. Checks
---------------------------------------------------------------

-- Duplicate rows: 34,335
-- Most of them come from the two Excel sheets overlapping (1-9 Dec 2010 is in both).
SELECT COUNT(*) - (SELECT COUNT(*) FROM (SELECT DISTINCT * FROM sales_raw) d) AS duplicate_rows
FROM sales_raw;

-- Missing customer ID: 243,007 rows (about 23%)
-- These are still real sales, so I keep them for revenue but not for customer analysis.
SELECT COUNT(*) AS missing_customer
FROM sales_raw
WHERE customer_id IS NULL;

-- Cancelled invoices: 19,494 rows
SELECT COUNT(*) AS cancellations
FROM sales_raw
WHERE invoice LIKE 'C%';

-- Negative quantity without a cancellation: 3,457 rows
-- Most have no description, the rest say "damaged", "missing", "thrown away"...
-- so these are stock adjustments, not sales. Excluded.
SELECT TOP 20 description, quantity, price
FROM sales_raw
WHERE quantity < 0 AND invoice NOT LIKE 'C%';

-- Price zero or negative: 6,207 rows
SELECT COUNT(*) AS bad_price
FROM sales_raw
WHERE price <= 0;

-- Stock codes that are not products (postage, fees, manual adjustments, vouchers)
SELECT stock_code, MIN(description) AS example, COUNT(*) AS lines
FROM sales_raw
WHERE stock_code NOT LIKE '[0-9][0-9][0-9]%'
GROUP BY stock_code
ORDER BY lines DESC;

---------------------------------------------------------------
-- 2. Clean tables
---------------------------------------------------------------

DROP TABLE IF EXISTS sales;
DROP TABLE IF EXISTS returns;

-- sales: no duplicates, no cancellations, positive quantity and price, real products only
SELECT DISTINCT
    invoice,
    stock_code,
    description,
    quantity,
    price,
    quantity * price           AS revenue,
    invoice_date,
    CAST(invoice_date AS DATE) AS order_date,
    customer_id,
    country
INTO sales
FROM sales_raw
WHERE invoice NOT LIKE 'C%'
  AND quantity > 0
  AND price > 0
  AND stock_code NOT IN ('POST', 'DOT', 'M', 'C2', 'D', 'S', 'B', 'BANK CHARGES', 'AMAZONFEE', 'CRUK')
  AND stock_code NOT LIKE 'ADJUST%'
  AND stock_code NOT LIKE 'TEST%'
  AND stock_code NOT LIKE 'gift%';

-- returns: cancelled lines for real products (quantity is negative, so I flip the sign)
SELECT DISTINCT
    invoice,
    stock_code,
    description,
    -quantity                  AS quantity,
    price,
    -quantity * price          AS returned_value,
    CAST(invoice_date AS DATE) AS return_date,
    customer_id,
    country
INTO returns
FROM sales_raw
WHERE invoice LIKE 'C%'
  AND stock_code NOT IN ('POST', 'DOT', 'M', 'C2', 'D', 'S', 'B', 'BANK CHARGES', 'AMAZONFEE', 'CRUK')
  AND stock_code NOT LIKE 'ADJUST%'
  AND stock_code NOT LIKE 'TEST%'
  AND stock_code NOT LIKE 'gift%';

---------------------------------------------------------------
-- 3. Two order-entry mistakes
---------------------------------------------------------------
-- When I looked at the biggest returns (Q5 in 03_analysis.sql), the top two were
-- huge orders cancelled 12-16 minutes after they were entered (same customer, same product):
--   541431 / C541433  18 Jan 2011  74,215 storage jars     (GBP 77k)
--   581483 / C581484   9 Dec 2011  80,995 'Little Birdie'  (GBP 168k)
-- They look like typing mistakes, not real sales or returns. Left in, they make
-- Jan and Dec 2011 look like terrible return months and push 'Little Birdie' into the top 10.
DELETE FROM sales   WHERE invoice IN ('541431', '581483');
DELETE FROM returns WHERE invoice IN ('C541433', 'C581484');

-- Final row counts
SELECT 'sales' AS table_name, COUNT(*) AS rows FROM sales
UNION ALL
SELECT 'returns', COUNT(*) FROM returns;
