# Charts for the README.
# Input: the query results I saved from SQL Server into outputs/ (see sql/03_analysis.sql)

library(ggplot2)
library(scales)

blue <- "#257de0"

# 1. Monthly revenue, 2010 vs 2011 --------------------------------------------
monthly <- read.csv("outputs/monthly_revenue.csv")
monthly$month <- as.Date(monthly$month)
monthly$year  <- format(monthly$month, "%Y")
monthly$month_num <- as.numeric(format(monthly$month, "%m"))
two_years <- subset(monthly, year %in% c("2010", "2011") & month_num <= 11)

ggplot(two_years, aes(month_num, revenue, colour = year)) +
  geom_line(linewidth = 1) +
  geom_point() +
  scale_x_continuous(breaks = 1:11, labels = month.abb[1:11]) +
  scale_y_continuous(labels = label_number(prefix = "£", scale = 1e-3, suffix = "k", big.mark = ",")) +
  scale_colour_manual(values = c("2010" = "grey60", "2011" = blue)) +
  labs(title = "Monthly revenue, Jan-Nov", x = NULL, y = NULL, colour = NULL) +
  theme_minimal()
ggsave("images/monthly_revenue.png", width = 8, height = 4.5, dpi = 120, bg = "white")

# 2. Top countries outside the UK ----------------------------------------------
countries <- read.csv("outputs/revenue_by_country.csv")
abroad <- subset(countries, country != "United Kingdom")

ggplot(abroad, aes(reorder(country, revenue), revenue)) +
  geom_col(fill = blue) +
  geom_text(aes(label = paste(customers, "customers")), hjust = -0.1, size = 3) +
  coord_flip() +
  scale_y_continuous(labels = label_number(prefix = "£", scale = 1e-3, suffix = "k", big.mark = ","),
                     expand = expansion(mult = c(0, 0.25))) +
  labs(title = "Top export markets (UK is 85% of revenue and left out)",
       x = NULL, y = "Revenue") +
  theme_minimal()
ggsave("images/export_markets.png", width = 8, height = 4.5, dpi = 120, bg = "white")

# 3. New vs returning customers ------------------------------------------------
cust <- read.csv("outputs/new_vs_returning.csv")
cust$month <- as.Date(cust$month)
cust_long <- rbind(
  data.frame(month = cust$month, type = "New",       customers = cust$new_customers),
  data.frame(month = cust$month, type = "Returning", customers = cust$returning_customers)
)

ggplot(cust_long, aes(month, customers, fill = type)) +
  geom_col() +
  scale_fill_manual(values = c("New" = "#f47230", "Returning" = blue)) +
  labs(title = "Customers buying each month",
       subtitle = "Data starts in Dec 2009, so everyone is 'new' that month. Dec 2011 has only 9 days.",
       x = NULL, y = "Customers", fill = NULL) +
  theme_minimal()
ggsave("images/new_vs_returning.png", width = 8, height = 4.5, dpi = 120, bg = "white")

# 4. Return rate ---------------------------------------------------------------
ret <- read.csv("outputs/return_rate.csv")
ret$month <- as.Date(ret$month)

ggplot(ret, aes(month, return_rate_pct)) +
  geom_col(fill = blue) +
  geom_hline(yintercept = median(ret$return_rate_pct), linetype = "dashed") +
  labs(title = "Returns as % of revenue",
       subtitle = paste0("Dashed line = median (", round(median(ret$return_rate_pct), 1), "%)"),
       x = NULL, y = "%") +
  theme_minimal()
ggsave("images/return_rate.png", width = 8, height = 4.5, dpi = 120, bg = "white")
