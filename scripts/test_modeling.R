# Tests for scripts/modeling.R. Run from forecast.ipynb, or: testthat::test_file("scripts/test_modeling.R")

library(testthat)
source("modeling.R")   # test_file runs from inside scripts/

# One fake agency-month table: `totals` per month starting Jan 2023, NA = month not submitted.
fake <- function(ori, totals, start = "2023-01") {
  t0 <- month_index(start)
  tibble(ori = ori, t = t0 + seq_along(totals) - 1L, month = month_label(t),
         submitted = !is.na(totals), total = coalesce(as.integer(totals), 0L))
}

test_that("month_index and month_label round-trip", {
  expect_equal(month_label(month_index(c("2024-01", "2024-12", "2025-03"))), c("2024-01", "2024-12", "2025-03"))
  expect_equal(month_index("2025-01") - month_index("2024-12"), 1L)
})

test_that("consistent_panel keeps only agencies that submitted every month", {
  am <- bind_rows(fake("A", rep(5, 12)), fake("B", c(rep(5, 11), NA)), fake("C", rep(5, 6)))
  expect_equal(consistent_panel(am, "2023-01", "2023-12"), "A")
})

test_that("consistent_panel ignores months outside the window", {
  am <- fake("A", c(NA, rep(5, 12)), start = "2022-12")
  expect_equal(consistent_panel(am, "2023-01", "2023-12"), "A")
})
