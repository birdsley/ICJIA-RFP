# Helpers for forecast_offenses.R (tested in test_modeling.R).
# Input: dashboard/violent-offenses/data/agency_month.csv, one row per agency-month.

library(dplyr)

OFFENSES <- c("Aggravated assault", "Robbery", "Rape", "Murder and nonnegligent manslaughter")

read_agency_month <- function(path = "dashboard/violent-offenses/data/agency_month.csv") {
  readr::read_csv(path, show_col_types = FALSE, col_types = readr::cols(ori = "c", month = "c", .default = "?")) |>
    mutate(t = month_index(month))
}

# "2024-03" -> 24290 (months since year 0), so month arithmetic is plain subtraction.
month_index <- function(month) as.integer(substr(month, 1, 4)) * 12L + as.integer(substr(month, 6, 7)) - 1L
month_label <- function(t) sprintf("%d-%02d", t %/% 12L, t %% 12L + 1L)

# Agencies that submitted every month from `from` to `to`. Only these feed the forecast, so a change in
# who reports can't look like a change in offenses.
consistent_panel <- function(am, from, to) {
  need <- month_index(to) - month_index(from) + 1L
  am |> filter(submitted, month >= from, month <= to) |>
    count(ori, name = "months") |> filter(months == need) |> pull(ori)
}
