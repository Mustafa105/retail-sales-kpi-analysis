# -----------------------------------------------------------------------------
# 02_kpi_charts.R
# Reads the KPI views from SQL Server (mart.kpi_*) and produces the charts and
# small summary tables used in the README.
#
# Usage:  Rscript R/02_kpi_charts.R            (run from the repo root)
# Needs:  odbc, DBI, dplyr, tidyr, ggplot2, scales, readr
# -----------------------------------------------------------------------------
suppressPackageStartupMessages({
  library(DBI); library(odbc); library(dplyr); library(tidyr)
  library(ggplot2); library(scales); library(readr)
})

con <- dbConnect(odbc::odbc(),
                 Driver   = "ODBC Driver 18 for SQL Server",
                 Server   = "localhost\\SQLEXPRESS",
                 Database = "RetailAnalytics",
                 Trusted_Connection = "Yes",
                 TrustServerCertificate = "Yes")
q <- function(sql) as_tibble(dbGetQuery(con, sql))

dir.create("images",  showWarnings = FALSE)
dir.create("outputs", showWarnings = FALSE)

# Shared style ---------------------------------------------------------------
blue   <- "#257de0"; orange <- "#f47230"; grey <- "#9c9c9c"; ink <- "#191919"
theme_kpi <- theme_minimal(base_size = 12) +
  theme(panel.grid.minor = element_blank(),
        panel.grid.major.x = element_blank(),
        panel.grid.major.y = element_line(colour = "#ececec"),
        plot.title = element_text(face = "bold", colour = ink),
        plot.subtitle = element_text(colour = "#666666"),
        plot.caption = element_text(colour = "#666666", size = 9),
        legend.position = "none")
save <- function(p, name, w = 9, h = 5) ggsave(file.path("images", name), p,
                                               width = w, height = h, dpi = 150, bg = "white")
src <- "Source: UCI Online Retail II (CC BY 4.0). Valid product sales only."

# 1. Monthly revenue, year 1 vs year 2 -----------------------------------------
monthly <- q("SELECT * FROM mart.kpi_monthly ORDER BY month_start") |>
  mutate(month_start = as.Date(month_start),
         fiscal_year = if_else(month_start < as.Date("2010-12-01"),
                               "Dec 2009 - Nov 2010", "Dec 2010 - Nov 2011"),
         month_lbl = factor(format(month_start, "%b"),
                            levels = c("Dec", month.abb[1:11])))
write_csv(monthly, "outputs/kpi_monthly.csv")

yr_tot <- monthly |> group_by(fiscal_year) |> summarise(rev = sum(revenue))
growth <- (yr_tot$rev[2] / yr_tot$rev[1] - 1) * 100
q4_share <- monthly |>
  mutate(peak = format(month_start, "%m") %in% c("09", "10", "11")) |>
  group_by(fiscal_year) |> summarise(share = sum(revenue[peak]) / sum(revenue))

nov <- monthly |> filter(month_lbl == "Nov") |> arrange(fiscal_year) |>
  transmute(y = revenue / 1e6, lab = c("Dec 09-Nov 10", "Dec 10-Nov 11"), col = c(blue, orange))

p1 <- ggplot(monthly, aes(month_lbl, revenue / 1e6, group = fiscal_year,
                          colour = fiscal_year)) +
  geom_line(linewidth = 1) + geom_point(size = 2.4) +
  # Direct labels at the line ends; the higher November value gets the upper label
  annotate("text", x = 12.25, y = nov$y + c(-0.06, 0.06)[rank(nov$y)],
           label = nov$lab, colour = nov$col, hjust = 0, fontface = "bold") +
  scale_colour_manual(values = c(blue, orange)) +
  scale_y_continuous(labels = label_number(prefix = "£", suffix = "M", accuracy = 0.1),
                     limits = c(0, NA)) +
  coord_cartesian(clip = "off") +
  labs(title = sprintf("Revenue grew %.1f%% year over year, with the same autumn peak", growth),
       subtitle = sprintf("Sep-Nov = %.0f%%-%.0f%% of annual revenue: stock and staffing plans need to be in place by August",
                          100 * min(q4_share$share), 100 * max(q4_share$share)),
       x = NULL, y = "Monthly revenue", caption = src) +
  theme_kpi + theme(plot.margin = margin(10, 110, 10, 10))
save(p1, "01_monthly_revenue_yoy.png")

# 2. Country concentration ---------------------------------------------------
country <- q("SELECT * FROM mart.kpi_country ORDER BY revenue_rank")
write_csv(country, "outputs/kpi_country.csv")
top <- country |> slice(2:11) |>
  mutate(country = reorder(country, revenue),
         lbl = sprintf("£%.0fk  (%d customers)", revenue / 1e3, customers))
uk_share <- country$revenue_share_pct[country$country == "United Kingdom"]
p2 <- ggplot(top, aes(revenue / 1e3, country)) +
  geom_col(fill = blue, width = 0.7) +
  geom_text(aes(label = lbl), hjust = -0.05, size = 3.4, colour = ink) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.45)),
                     labels = label_number(prefix = "£", suffix = "k")) +
  labs(title = sprintf("Outside the UK (%.0f%% of revenue), sales depend on very few accounts", uk_share),
       subtitle = sprintf("Top 10 export markets, Dec 2009 - Nov 2011. Ireland's £%.0fk comes from just %d customers.",
                          country$revenue[country$country == "EIRE"] / 1e3, country$customers[country$country == "EIRE"]),
       x = NULL, y = NULL, caption = src) +
  theme_kpi + theme(panel.grid.major.y = element_blank(),
                    panel.grid.major.x = element_line(colour = "#ececec"))
save(p2, "02_export_markets.png")

# 3. Product Pareto ------------------------------------------------------------
abc <- q("SELECT revenue_rank, cum_product_pct, cum_revenue_pct, abc_class
          FROM mart.kpi_product_abc ORDER BY revenue_rank")
a_n   <- sum(abc$abc_class == "A"); n_prod <- nrow(abc)
a_pct <- 100 * a_n / n_prod
write_csv(count(abc, abc_class, name = "products"), "outputs/kpi_abc_summary.csv")
p3 <- ggplot(abc, aes(cum_product_pct, cum_revenue_pct)) +
  geom_area(fill = blue, alpha = 0.12) +
  geom_line(colour = blue, linewidth = 1) +
  annotate("segment", x = a_pct, xend = a_pct, y = 0, yend = 80, colour = grey,
               linetype = "dashed") +
  annotate("segment", x = 0, xend = a_pct, y = 80, yend = 80, colour = grey,
               linetype = "dashed") +
  annotate("text", x = a_pct + 2, y = 72, hjust = 0, size = 3.8, colour = ink,
           label = sprintf("%s of %s products (%.0f%%)\ngenerate 80%% of revenue",
                           comma(a_n), comma(n_prod), a_pct)) +
  scale_x_continuous(labels = label_percent(scale = 1)) +
  scale_y_continuous(labels = label_percent(scale = 1), limits = c(0, 100)) +
  labs(title = "A classic Pareto: about a fifth of the range drives 80% of sales",
       subtitle = "Cumulative share of revenue vs share of products, ranked by revenue",
       x = "Share of products", y = "Share of revenue", caption = src) +
  theme_kpi
save(p3, "03_product_pareto.png", w = 8, h = 5)

# 4. Cohort retention heatmap ----------------------------------------------------
coh <- q("SELECT * FROM mart.kpi_cohort_retention") |>
  mutate(cohort_month = as.Date(cohort_month)) |>
  filter(months_since_first > 0, months_since_first <= 12,
         cohort_month <= as.Date("2010-12-01"))
write_csv(coh, "outputs/kpi_cohort_retention.csv")
p4 <- ggplot(coh, aes(months_since_first, reorder(format(cohort_month, "%Y-%m"),
                                                  desc(cohort_month)),
                      fill = retention_pct)) +
  geom_tile(colour = "white", linewidth = 0.6) +
  geom_text(aes(label = sprintf("%.0f", retention_pct),
                colour = retention_pct > 30), size = 3) +
  scale_fill_gradient(low = "#eaf2fc", high = "#0b4c96", name = "% retained") +
  scale_colour_manual(values = c("FALSE" = ink, "TRUE" = "white"), guide = "none") +
  scale_x_continuous(breaks = 1:12) +
  labs(title = "Only 1 in 5 new customers buys again in a typical later month",
       subtitle = paste("% of each first-purchase cohort buying again N months later (known customers only).",
                        "\nThe 2009-12 row is inflated: the data starts then, so it also holds long-standing customers."),
       x = "Months since first purchase", y = "First-purchase month", caption = src) +
  theme_kpi + theme(panel.grid = element_blank(), legend.position = "right")
save(p4, "04_cohort_retention.png", w = 9, h = 5.5)

# 5. Orders by weekday and hour ---------------------------------------------------
wh <- q("SELECT * FROM mart.kpi_weekday_hour") |>
  mutate(weekday_name = reorder(weekday_name, -weekday_num))
p5 <- ggplot(wh, aes(order_hour, weekday_name, fill = orders)) +
  geom_tile(colour = "white", linewidth = 0.6) +
  scale_fill_gradient(low = "#eaf2fc", high = "#0b4c96", name = "Orders") +
  scale_x_continuous(breaks = 6:20) +
  labs(title = "Orders arrive on weekday working hours, peaking around noon",
       subtitle = "Number of orders by weekday and hour. Saturdays are closed (one exception: 5 Dec 2009, 30 orders).",
       x = "Hour of day", y = NULL, caption = src) +
  theme_kpi + theme(panel.grid = element_blank(), legend.position = "right")
save(p5, "05_orders_weekday_hour.png", w = 9, h = 4)

# 6. Return rate ------------------------------------------------------------------
# Same-day order reversals are already excluded in SQL (see 02_clean_and_model.sql)
ret <- monthly |> select(month_start, revenue, returned_value, return_rate_pct)
write_csv(ret, "outputs/kpi_return_rate.csv")
spikes <- q("SELECT FORMAT(invoice_date, 'yyyy-MM') AS ym,
                    COUNT(DISTINCT invoice) AS return_invoices,
                    MAX(inv_value) AS largest_invoice
             FROM (SELECT invoice, invoice_date,
                          SUM(returned_value) OVER (PARTITION BY invoice) AS inv_value
                   FROM mart.fact_returns) x
             GROUP BY FORMAT(invoice_date, 'yyyy-MM')")
write_csv(spikes, "outputs/returns_by_month_detail.csv")
p6 <- ggplot(ret, aes(month_start, return_rate_pct)) +
  geom_hline(yintercept = median(ret$return_rate_pct), colour = grey, linetype = "dashed") +
  geom_line(colour = blue, linewidth = 1) + geom_point(colour = blue, size = 2) +
  annotate("text", x = as.Date("2011-11-25"), y = median(ret$return_rate_pct) - 0.25,
           hjust = 1, size = 3.3, colour = "#666666",
           label = sprintf("Median %.1f%%", median(ret$return_rate_pct))) +
  annotate("text", x = as.Date("2010-05-20"), y = max(ret$return_rate_pct[format(ret$month_start, "%Y-%m") == "2010-05"]) + 0.45,
           hjust = 0, size = 3.3, colour = ink,
           label = "May 2010: many small returns\n(broad issue, worth a root-cause check)") +
  annotate("text", x = as.Date("2011-04-20"), y = max(ret$return_rate_pct[format(ret$month_start, "%Y-%m") == "2011-04"]) + 0.45,
           hjust = 0, size = 3.3, colour = ink,
           label = "Apr 2011: one customer cancelled\na large multi-line order") +
  scale_y_continuous(labels = label_percent(scale = 1), limits = c(0, NA),
                     expand = expansion(mult = c(0, 0.2))) +
  scale_x_date(date_labels = "%b %y", date_breaks = "3 months") +
  labs(title = "Returns run at about 2% of revenue, with two spikes of different kinds",
       subtitle = "Returned value as % of product revenue (same-day order corrections excluded)",
       x = NULL, y = "Return rate", caption = src) +
  theme_kpi
save(p6, "06_return_rate.png")

dbDisconnect(con)
cat(sprintf("YoY growth %.1f%% | Sep-Nov share %.1f%% / %.1f%% | A products %d of %d (%.1f%%)\n",
            growth, 100 * q4_share$share[1], 100 * q4_share$share[2], a_n, n_prod, a_pct))
cat(sprintf("Median return rate %.2f%%\n", median(ret$return_rate_pct)))
