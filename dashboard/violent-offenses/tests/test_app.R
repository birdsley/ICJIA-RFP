# Tests for the violent offenses app. Run from the project folder:
# Rscript -e 'testthat::test_dir("dashboard/violent-offenses/tests")'
# The expected figures match the approved prototype and the notebook (2022 to 2025, all offenses).

library(testthat)
source("../R/calc.R")   # test_dir runs from inside tests/

am <- read_agency_month("../data/agency_month.csv")
cov <- readr::read_csv("../data/coverage_by_county.csv", show_col_types = FALSE)
summary_csv <- readr::read_csv("../forecast/summary.csv", show_col_types = FALSE)
y <- c(2022, 2025)

test_that("statewide figures match the prototype", {
  k <- vo_kpis(am, cov, y, OFFENSES)
  expect_equal(k$total, 134331)
  expect_equal(k$rate, 313.8)
  expect_equal(k$coverage_pct, 93.4)
  expect_equal(k$last12, 29801)
  expect_equal(k$prev12, 34336)
  expect_equal(k$change_pct, -13.2)
  expect_equal(k$agencies24, 419)
})

test_that("Cook and Peoria match the prototype", {
  ct <- county_table(am, cov, y, OFFENSES)
  expect_equal(ct$county[1], "Cook")
  expect_equal(ct$offenses[ct$county == "Cook"], 72431)
  expect_equal(ct$rate[ct$county == "Cook"], 375.9)
  expect_equal(ct$offenses[ct$county == "Peoria"], 6459)
  expect_equal(ct$rate[ct$county == "Peoria"], 924.0)
  expect_false("Statewide agency" %in% ct$county)
})

test_that("filters and breakdowns add up", {
  m <- monthly_counts(am, y, OFFENSES)
  expect_equal(nrow(m$total), 48)
  expect_equal(sum(m$total$offenses), 134331)
  expect_equal(sum(m$by_offense$offenses), 134331)
  expect_equal(sum(quarterly_counts(m$total)$offenses), 134331)
  expect_equal(vo_kpis(am, cov, y, character(0))$total, 0)
  robbery <- vo_kpis(am, cov, y, "Robbery")$total
  expect_lt(robbery, 134331)
  mix <- offense_mix(am, y, OFFENSES, "Cook")
  expect_equal(sum(mix$offenses), 72431)
  expect_equal(sum(agency_table(am, y, OFFENSES, "Peoria")$offenses), 6459)
})

test_that("forecast summary gives the expected verdicts", {
  all <- summary_csv[summary_csv$offense == "All violent offenses", ]
  expect_equal(round(all$ets_mape, 1), 6.6)
  expect_equal(round(all$best_rule_mape, 1), 12.2)
  expect_equal(round(all$coverage80, 1), 83.3)
  expect_true(all$reliable)
  expect_false(summary_csv$reliable[summary_csv$offense == "Robbery"])
  expect_equal(form_words("ETS(A,N,A)"), "Exponential smoothing with no trend and a yearly pattern of fixed size.")
})

test_that("the app opens the overview, a county and the forecast", {
  shiny::testServer(shiny::shinyAppDir(".."), {
    session$setInputs(years = y, offense = OFFENSES, fc_offense = "All violent offenses", fc_h = "1")
    expect_equal(k()$total, 134331)
    expect_equal(output$view, "overview")
    expect_equal(ct()$county[1], "Cook")

    session$setInputs(pick = "Cook")
    expect_equal(output$view, "county")
    expect_equal(ck()$total, 72431)
    expect_equal(output$c_name, "Cook County")

    session$setInputs(map_geojson_click = list(properties = list(name = "Peoria")))
    expect_equal(ck()$total, 6459)

    expect_match(as.character(output$fc_mape$html), "6.6%")
    session$setInputs(fc_offense = "Robbery")
    expect_match(as.character(output$fc_verdict$html), "use with caution")
  })
})
