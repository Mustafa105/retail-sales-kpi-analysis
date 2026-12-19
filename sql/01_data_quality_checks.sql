/* =============================================================================
   01_data_quality_checks.sql
   Profiles the raw table BEFORE any cleaning and stores every result in
   dq.check_results, so the cleaning decisions in 02_clean_and_model.sql are
   documented and repeatable.

   Each check answers: how many rows are affected, what share of the data that
   is, and what we decided to do about it.
============================================================================= */
USE RetailAnalytics;
GO
SET NOCOUNT ON;

DROP TABLE IF EXISTS dq.check_results;
CREATE TABLE dq.check_results (
    check_id       INT IDENTITY(1,1) PRIMARY KEY,
    check_name     NVARCHAR(120),
    rows_affected  INT,
    pct_of_rows    DECIMAL(6,2),
    severity       NVARCHAR(10),      -- High / Medium / Low / Info
    action_taken   NVARCHAR(250)
);

DECLARE @total INT = (SELECT COUNT(*) FROM raw.online_retail);

-- Helper pattern: every INSERT below uses the same structure.
-- 1. Values that cannot be converted to the expected data type ---------------
INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Unparseable quantity / price / date',
       COUNT(*), 100.0 * COUNT(*) / @total, 'High',
       'Would be excluded; none found, so no action needed'
FROM raw.online_retail
WHERE TRY_CAST(quantity AS INT)              IS NULL
   OR TRY_CAST(price AS DECIMAL(12,3))       IS NULL
   OR TRY_CAST(invoice_date AS DATETIME2(0)) IS NULL;

-- 2. Exact duplicate rows (same values in every business column) -------------
WITH d AS (
    SELECT ROW_NUMBER() OVER (
             PARTITION BY invoice, stock_code, description, quantity,
                          invoice_date, price, customer_id, country
             ORDER BY source_sheet) AS rn
    FROM raw.online_retail
)
INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Exact duplicate rows (incl. overlap between the two sheets)',
       COUNT(*), 100.0 * COUNT(*) / @total, 'High',
       'Keep first occurrence, drop the copies'
FROM d WHERE rn > 1;

-- 3. The two source sheets overlap (1-9 Dec 2010 appears in both) ------------
INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Rows dated 1-9 Dec 2010 in the 2009-2010 sheet (overlap period)',
       COUNT(*), 100.0 * COUNT(*) / @total, 'High',
       'Explains ~2/3 of duplicates (22,844 of 34,335 fall in 1-9 Dec 2010); the rest repeat inside one sheet'
FROM raw.online_retail
WHERE source_sheet = 'Year 2009-2010'
  AND invoice_date >= '2010-12-01';

-- 4. Missing customer ID ------------------------------------------------------
INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Missing customer_id',
       COUNT(*), 100.0 * COUNT(*) / @total, 'Medium',
       'Keep for revenue KPIs; exclude from customer KPIs (retention, revenue per customer)'
FROM raw.online_retail
WHERE customer_id IS NULL;

-- 5. Cancelled invoices (invoice number starts with C) ------------------------
INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Cancellation lines (invoice starts with C)',
       COUNT(*), 100.0 * COUNT(*) / @total, 'Info',
       'Flag as is_cancellation; report separately as returns, exclude from gross sales'
FROM raw.online_retail
WHERE invoice LIKE 'C%';

-- 6. Negative quantity that is NOT a cancellation -----------------------------
INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Negative quantity on a non-cancelled invoice (stock write-offs)',
       COUNT(*), 100.0 * COUNT(*) / @total, 'Medium',
       'Exclude from sales; these are stock adjustments with no price'
FROM raw.online_retail
WHERE invoice NOT LIKE 'C%'
  AND TRY_CAST(quantity AS INT) < 0;

-- 7. Zero or negative unit price ----------------------------------------------
INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Zero or negative unit price',
       COUNT(*), 100.0 * COUNT(*) / @total, 'Medium',
       'Exclude from sales (free samples, write-offs, bad-debt adjustments)'
FROM raw.online_retail
WHERE TRY_CAST(price AS DECIMAL(12,3)) <= 0;

-- 8. Non-product lines (postage, fees, manual adjustments, test items) -------
INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Non-product stock codes (postage, fees, adjustments, vouchers, tests)',
       COUNT(*), 100.0 * COUNT(*) / @total, 'Medium',
       'Flag as is_non_product; exclude from product sales KPIs'
FROM raw.online_retail
WHERE stock_code IN ('POST','DOT','M','C2','D','S','B','BANK CHARGES',
                     'AMAZONFEE','CRUK')
   OR stock_code LIKE 'ADJUST%'
   OR stock_code LIKE 'TEST%'
   OR stock_code LIKE 'gift[_]%'
   OR invoice LIKE 'A%';

-- 9. Missing product description ----------------------------------------------
INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Missing product description',
       COUNT(*), 100.0 * COUNT(*) / @total, 'Low',
       'Use the most common description of the same stock_code in dim_product'
FROM raw.online_retail
WHERE description IS NULL;

-- 10. Same stock code sold under several descriptions -------------------------
INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Stock codes with more than one description',
       COUNT(*), NULL, 'Low',
       'Standardise to the most frequent description (count is stock codes, not rows)'
FROM (SELECT stock_code
      FROM raw.online_retail
      WHERE description IS NOT NULL
      GROUP BY stock_code
      HAVING COUNT(DISTINCT description) > 1) x;

-- 11. Unit-price outliers (above the 99.9th percentile of positive prices) ---
WITH p AS (
    SELECT DISTINCT PERCENTILE_CONT(0.999) WITHIN GROUP
           (ORDER BY TRY_CAST(price AS DECIMAL(12,3))) OVER () AS p999
    FROM raw.online_retail
    WHERE TRY_CAST(price AS DECIMAL(12,3)) > 0
)
INSERT dq.check_results (check_name, rows_affected, pct_of_rows, severity, action_taken)
SELECT 'Unit price above 99.9th percentile (possible outliers)',
       COUNT(*), 100.0 * COUNT(*) / @total, 'Info',
       'Reviewed: 95% are postage/manual/adjustment lines already flagged by check 8; kept, not capped'
FROM raw.online_retail r CROSS JOIN p
WHERE TRY_CAST(r.price AS DECIMAL(12,3)) > p.p999;

-- Summary ---------------------------------------------------------------------
SELECT check_id, check_name, rows_affected, pct_of_rows, severity, action_taken
FROM dq.check_results
ORDER BY check_id;
GO
