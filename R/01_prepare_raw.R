# -----------------------------------------------------------------------------
# 01_prepare_raw.R
# Converts the UCI "Online Retail II" Excel workbook (2 sheets) into ONE
# tab-separated file that SQL Server can bulk-load (sql/00_setup_and_load.sql).
#
# Nothing is cleaned here on purpose: the raw file keeps every row, including
# duplicates and errors, so data-quality checks happen in SQL and are logged.
#
# Usage:  Rscript R/01_prepare_raw.R path/to/online_retail_II.xlsx output.tsv
# -----------------------------------------------------------------------------
library(readxl)

args    <- commandArgs(trailingOnly = TRUE)
in_xlsx <- if (length(args) >= 1) args[1] else "data/online_retail_II.xlsx"
out_tsv <- if (length(args) >= 2) args[2] else "data/online_retail_ii_combined.tsv"

col_types <- c("text", "text", "text", "numeric", "date", "numeric", "text", "text")
col_names <- c("invoice", "stock_code", "description", "quantity",
               "invoice_date", "price", "customer_id", "country")

sheets <- excel_sheets(in_xlsx)
raw <- do.call(rbind, lapply(sheets, function(s) {
  d <- read_excel(in_xlsx, sheet = s, col_types = col_types)
  names(d) <- col_names
  d$source_sheet <- s            # keep lineage: which sheet each row came from
  d
}))

# Only formatting changes needed for a safe bulk load
raw$description  <- gsub("[\t\r\n]", " ", raw$description)        # no stray delimiters
raw$invoice_date <- format(raw$invoice_date, "%Y-%m-%d %H:%M:%S")
raw$customer_id  <- sub("\\.0$", "", raw$customer_id)

# Binary connection => LF line endings on every OS
con <- file(out_tsv, open = "wb", encoding = "UTF-8")
write.table(raw, con, sep = "\t", quote = FALSE, row.names = FALSE, na = "",
            eol = "\n")
close(con)

cat("Rows written:", nrow(raw), "\n")
print(table(raw$source_sheet))
