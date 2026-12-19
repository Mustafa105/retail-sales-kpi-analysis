/* =============================================================================
   00_setup_and_load.sql
   Creates the RetailAnalytics database, its schemas, and loads the raw file.

   Run with sqlcmd (DataPath = full path to the prepared .tsv file):
     sqlcmd -S localhost\SQLEXPRESS -E -C -i sql\00_setup_and_load.sql
            -v DataPath="C:\Users\Public\retail_data\online_retail_ii_combined.tsv"

   The .tsv is produced by R/01_prepare_raw.R from the UCI Excel workbook
   (both sheets stacked, plus a source_sheet column).
   Note: the SQL Server service account must be able to read DataPath.
============================================================================= */

IF DB_ID('RetailAnalytics') IS NULL
    CREATE DATABASE RetailAnalytics;
GO
USE RetailAnalytics;
GO

-- raw   = data exactly as received (all text, nothing fixed)
-- dq    = data-quality results
-- clean = typed, de-duplicated, flagged rows
-- mart  = reporting layer (star schema views used by Power BI / Excel / R)
IF SCHEMA_ID('raw')   IS NULL EXEC('CREATE SCHEMA raw');
IF SCHEMA_ID('dq')    IS NULL EXEC('CREATE SCHEMA dq');
IF SCHEMA_ID('clean') IS NULL EXEC('CREATE SCHEMA clean');
IF SCHEMA_ID('mart')  IS NULL EXEC('CREATE SCHEMA mart');
GO

DROP TABLE IF EXISTS raw.online_retail;
CREATE TABLE raw.online_retail (
    invoice       NVARCHAR(20),
    stock_code    NVARCHAR(20),
    description   NVARCHAR(400),
    quantity      NVARCHAR(20),
    invoice_date  NVARCHAR(30),
    price         NVARCHAR(30),
    customer_id   NVARCHAR(20),
    country       NVARCHAR(60),
    source_sheet  NVARCHAR(30)
);
GO

BULK INSERT raw.online_retail
FROM '$(DataPath)'
WITH (
    FIRSTROW        = 2,
    FIELDTERMINATOR = '\t',
    ROWTERMINATOR   = '0x0a',  -- LF line endings
    CODEPAGE        = '65001',
    TABLOCK
);
GO

-- Reconciliation: rows in the database must match rows in the source file.
SELECT source_sheet, COUNT(*) AS rows_loaded
FROM raw.online_retail
GROUP BY source_sheet
ORDER BY source_sheet;
GO
