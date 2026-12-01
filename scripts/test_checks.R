# Tests for scripts/checks.R. The notebook runs these first; run alone with
# Rscript -e 'testthat::test_file("scripts/test_checks.R")' from the project folder.
source("checks.R")   # testthat runs this file from inside scripts/

df <- tibble(id = c(1, 2, 2), age = c(30, 150, NA), race = c("White", "white ", "Black"),
             start = as.Date(c("2024-01-01", "2024-03-01", "2024-02-01")),
             end = as.Date(c("2024-01-05", "2024-02-01", "2024-02-02")))

test_that("hard checks catch the problem they name", {
  expect_false(chk_columns(df, c("id", "county"))$pass)
  expect_false(chk_unique(df, "id")$pass)
  expect_true(chk_unique(df, c("id", "age"))$pass)
  expect_false(chk_allowed(df, "race", c("White", "Black"))$pass)
  expect_false(chk_range(df, "age", 0, 110)$pass)
  expect_false(chk_order(df, "start", "end")$pass)
  expect_false(chk_no_identifiers(df, "id", "out")$pass)
  expect_true(chk_reconcile(10, 10, "total")$pass)
  expect_false(chk_reconcile(9, 10, "total")$pass)
})

test_that("soft profiles", {
  expect_equal(nrow(label_variants(df, "race")), 2)
  expect_equal(missing_by(df)$age, 1 / 3)
  flags <- yoy_flags(tibble(year = 2020:2022, n = c(10, 20, 21)))
  expect_equal(flags$year, 2021)
  expect_equal(month_gaps(as.Date(c("2024-01-15", "2024-04-02"))), c("2024-02", "2024-03"))
})

test_that("latest_raw explains a missing file", {
  expect_error(latest_raw("nope", dir = tempdir()), "No file starting with 'nope'")
})


test_that("only counts between 1 and below-1 are hidden", {
  out <- suppress_small(data.frame(n = c(0, 1, 9, 10, NA)), below = 10)
  expect_equal(out$n, c(0, NA, NA, 10, NA))
  expect_equal(out$suppressed, c(FALSE, TRUE, TRUE, FALSE, FALSE))
})
