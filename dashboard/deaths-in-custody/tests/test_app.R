# Tests for the deaths in custody app. Run from the project folder:
# Rscript -e 'testthat::test_dir("dashboard/deaths-in-custody/tests")'
# The expected figures match the approved prototype and the notebook (2016 to 2026, all filters on).

library(testthat)
source("../R/calc.R")   # test_dir runs from inside tests/

deaths <- read_deaths("../data/deaths.csv")
manners <- unique(deaths$manner)
types <- unique(deaths$agency_type)
all_years <- c(2016, 2026)
dixon <- "Dixon Correctional Center"

test_that("overview figures match the prototype", {
  k <- overview_kpis(deaths, all_years, manners, types)
  expect_equal(k$total, 1505)
  expect_equal(k$last12, 173)
  expect_equal(k$avg12, 140.3)
  expect_equal(k$change_pct, 23.3)
  expect_equal(k$top_manner, "Natural causes")
  expect_equal(k$top_manner_n, 87)
  expect_equal(k$median_age, 55)
})

test_that("Dixon Correctional Center figures match the prototype", {
  f <- facility_kpis(deaths, dixon, all_years, manners, types)
  expect_equal(f$total, 130)
  expect_equal(f$last12, 12)
  expect_equal(f$avg12, 12.4)
  expect_equal(f$change_pct, -3.4)

  sel <- filter_deaths(deaths, all_years, manners, types, dixon)
  sex <- demo_table(sel, "sex", c("Male", "Female", "Unknown"))
  expect_equal(sex$deaths[sex$category == "Male"], 130)
  expect_equal(sum(sex$deaths), 130)
  race <- demo_table(sel, "race")
  expect_equal(setNames(race$deaths, race$category), c(White = 62, Black = 55, Asian = 1, Unknown = 12))
  expect_equal(tail(race$category, 1), "Unknown")
})

test_that("filters narrow the counts", {
  expect_equal(nrow(filter_deaths(deaths, all_years, character(0), types)), 0)
  k <- overview_kpis(deaths, all_years, character(0), types)
  expect_equal(k$top_manner, "None")
  expect_true(is.na(k$change_pct))
  expect_equal(overview_kpis(deaths, c(2026, 2026), manners, types)$total, 92)
})

test_that("monthly counts cover every month and add up", {
  sel <- filter_deaths(deaths, all_years, manners, types)
  m <- monthly_counts(sel, all_years, "2026-06", manners)
  expect_equal(nrow(m$total), 10 * 12 + 6)
  expect_equal(sum(m$total$deaths), 1505)
  expect_equal(sum(m$by_manner$deaths), 1505)
  expect_equal(sum(quarterly_counts(m$total)$deaths), 1505)
})

test_that("facility table puts the most deaths first", {
  f <- facility_table(filter_deaths(deaths, all_years, manners, types))
  expect_equal(f$facility[1], dixon)
  expect_equal(sum(f$deaths), 1505)
})

test_that("the app opens the overview and a facility", {
  shiny::testServer(shiny::shinyAppDir(".."), {
    session$setInputs(years = all_years, manner = manners, type = types)
    expect_equal(k()$total, 1505)
    expect_equal(nrow(fac()), length(unique(deaths$facility)))
    expect_match(as.character(output$lede$html), "1,505")

    session$setInputs(pick = dixon)
    expect_equal(facility(), dixon)
    expect_equal(fk()$total, 130)
    expect_equal(output$f_name, dixon)
    expect_equal(nrow(fsel()), 130)

    session$setInputs(map_marker_click = list(id = "Menard Correctional Center"))
    expect_equal(facility(), "Menard Correctional Center")
  })
})
