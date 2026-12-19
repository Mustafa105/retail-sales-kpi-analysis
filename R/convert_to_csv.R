# The dataset comes as one Excel file with two sheets (2009-2010 and 2010-2011).
# SQL Server can't import .xlsx easily, so I stack both sheets into one
# tab-separated file and load that with BULK INSERT.

library(readxl)

xlsx_file <- "data/online_retail_II.xlsx"
out_file  <- "data/online_retail.tsv"

sheet1 <- read_excel(xlsx_file, sheet = 1)
sheet2 <- read_excel(xlsx_file, sheet = 2)
all_rows <- rbind(sheet1, sheet2)

# tabs inside product descriptions would break the import
all_rows$Description <- gsub("\t", " ", all_rows$Description)
all_rows$InvoiceDate <- format(all_rows$InvoiceDate, "%Y-%m-%d %H:%M:%S")

write.table(all_rows, out_file, sep = "\t", quote = FALSE,
            row.names = FALSE, na = "", fileEncoding = "UTF-8")

nrow(all_rows)  # should be 1,067,371
