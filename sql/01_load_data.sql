-- 01_load_data.sql
-- Create the database and load the raw file (output of R/convert_to_csv.R).
-- Change the file path in BULK INSERT to where you saved online_retail.tsv.

CREATE DATABASE OnlineRetail;
GO
USE OnlineRetail;
GO

CREATE TABLE sales_raw (
    invoice       VARCHAR(20),
    stock_code    VARCHAR(20),
    description   NVARCHAR(300),
    quantity      INT,
    invoice_date  DATETIME2(0),
    price         DECIMAL(10,3),
    customer_id   INT,
    country       VARCHAR(50)
);

BULK INSERT sales_raw
FROM 'C:\data\online_retail.tsv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = '\t', CODEPAGE = '65001');

-- should match the Excel file: 1,067,371 rows
SELECT COUNT(*) AS rows_loaded FROM sales_raw;
