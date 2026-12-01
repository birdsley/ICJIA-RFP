# Three-month forecast of violent offenses, statewide and by offense type, with a backtest that shows whether
# it beats simple rules. Sourced by forecast.ipynb. Defines:
#   fc_series    monthly counts for the consistent panel: one series per offense plus "All violent offenses"
#   fc_backtest  every backtest forecast next to what actually happened
#   fc_accuracy  error by model and series (lower is better), plus how often the 80% range held the actual
#   fc_summary   one row per series: ETS form, its backtest error vs the best simple rule, and whether it is
#                reliable enough to show (rule below)
#   fc_forecast  the next 3 months from ETS, with 80% and 95% ranges
#
# Only agencies that submitted every month of the training years are used (consistent_panel), so the series
# measures offenses, not who started reporting. The forecast therefore covers those agencies, not all of
# Illinois; the notebook states their share of offenses.
#
# Backtest: for each month from Jan to Oct 2025, fit on everything before it and forecast 1-3 months ahead.
# Two simple rules are the bar to beat: last month's count (naive) and the same month last year (seasonal naive).
#
# The forecast uses ETS for every series. It was the most accurate model, or within half a point of it, on all
# five series in the 2025 backtest. Picking a different winner per series from 10 backtest folds overfits:
# seasonal ARIMA "won" murder by copying a one-off low February.

source("scripts/modeling.R")
suppressPackageStartupMessages({ library(tsibble); library(fable); library(fabletools) })

FC_FROM <- "2022-01"
FC_TO <- "2025-12"
FC_HORIZON <- 3

am <- read_agency_month()
fc_panel <- consistent_panel(am, FC_FROM, FC_TO)

fc_series <- am |>
  filter(ori %in% fc_panel, month >= FC_FROM, month <= FC_TO) |>
  tidyr::pivot_longer(all_of(OFFENSES), names_to = "offense", values_to = "n") |>
  group_by(month, offense) |> summarise(n = sum(n), .groups = "drop") |>
  bind_rows(am |> filter(ori %in% fc_panel, month >= FC_FROM, month <= FC_TO) |>
              group_by(month) |> summarise(n = sum(total), .groups = "drop") |> mutate(offense = "All violent offenses")) |>
  mutate(month = yearmonth(month)) |>
  as_tsibble(key = offense, index = month)

fc_models <- function(data) data |> model(
  `Naive (last month)` = NAIVE(n),
  `Seasonal naive (same month last year)` = SNAIVE(n),
  `Exponential smoothing (ETS)` = ETS(n),
  `Seasonal ARIMA` = ARIMA(n)
)

# Rolling origin: training sets end Dec 2024, Jan 2025, ..., Sep 2025.
first_origin <- yearmonth("2024-12")
folds <- fc_series |>
  stretch_tsibble(.init = 36, .step = 1, .id = "fold") |>
  group_by(fold) |> filter(max(month) >= first_origin, max(month) <= yearmonth(FC_TO) - FC_HORIZON) |> ungroup()
origins <- folds |> as_tibble() |> group_by(fold) |> summarise(origin = max(month))

fc_backtest <- folds |> fc_models() |> forecast(h = FC_HORIZON) |>
  hilo(80) |> unpack_hilo(`80%`) |>
  as_tibble() |>
  left_join(origins, by = "fold") |>
  mutate(horizon = as.integer(month - origin)) |>
  left_join(as_tibble(fc_series) |> rename(actual = n), by = c("offense", "month")) |>
  transmute(offense, model = .model, origin = format(origin, "%Y-%m"), month = format(month, "%Y-%m"), horizon,
            forecast = .mean, lower80 = `80%_lower`, upper80 = `80%_upper`, actual)

fc_accuracy <- fc_backtest |>
  group_by(offense, model) |>
  summarise(mape = mean(abs(forecast - actual) / actual) * 100,   # average miss as % of the actual
            mae = mean(abs(forecast - actual)),
            bias_pct = sum(forecast - actual) / sum(actual) * 100,  # + = forecasts too high on average
            coverage80 = mean(actual >= lower80 & actual <= upper80) * 100,
            .groups = "drop") |>
  arrange(offense, mape)

# Reliable = ETS misses by at least 10% less than the better simple rule, and its 80% range held the actual
# count in 70-90% of backtest months (a range that holds far more or less often is not honest).
RULES <- c("Naive (last month)", "Seasonal naive (same month last year)")
fc_fit <- fc_series |> model(ets = ETS(n))   # the real model: ETS fit on all of 2022-2025
fc_summary <- fc_accuracy |> filter(model == "Exponential smoothing (ETS)") |>
  select(offense, ets_mape = mape, ets_bias_pct = bias_pct, coverage80) |>
  left_join(fc_accuracy |> filter(model %in% RULES) |> group_by(offense) |> slice_min(mape, n = 1, with_ties = FALSE) |>
              ungroup() |> select(offense, best_rule = model, best_rule_mape = mape), by = "offense") |>
  left_join(tibble(offense = fc_fit$offense, ets_form = gsub("[<>]", "", format(fc_fit$ets))), by = "offense") |>
  mutate(reliable = ets_mape <= 0.9 * best_rule_mape & coverage80 >= 70 & coverage80 <= 90)

# Counts can't go below zero, so neither can the ranges.
fc_forecast <- fc_fit |> forecast(h = FC_HORIZON) |>
  hilo(c(80, 95)) |> unpack_hilo(c(`80%`, `95%`)) |>
  as_tibble() |>
  transmute(offense, month = format(month, "%Y-%m"), forecast = round(.mean),
            lower80 = pmax(0, round(`80%_lower`)), upper80 = round(`80%_upper`),
            lower95 = pmax(0, round(`95%_lower`)), upper95 = round(`95%_upper`))
