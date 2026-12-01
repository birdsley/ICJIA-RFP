# Calculations for the violent offenses app, ported from the dash.calc blocks in prototype/app.js.
# Plain functions of the CSV tables and the filter values, so tests can call them without Shiny.

library(dplyr)

OFFENSES <- c("Aggravated assault", "Robbery", "Rape", "Murder and nonnegligent manslaughter")
STATEWIDE <- "Statewide agency"
ETS <- "Exponential smoothing (ETS)"

read_agency_month <- function(path = "data/agency_month.csv") {
  am <- readr::read_csv(path, show_col_types = FALSE, col_types = readr::cols(month = "c", ori = "c"))
  am[am$year >= 2021, ]   # 2020 had one NIBRS agency in Illinois; it is never shown
}

# Offenses in each row for the chosen offense types.
count_of <- function(rows, offs) if (length(offs)) rowSums(rows[, offs, drop = FALSE]) else rep(0, nrow(rows))

# "ori year" keys of agency-years that submitted all 12 months (full-year reporters).
full_years <- function(am) {
  n <- table(paste(am$ori[am$submitted], am$year[am$submitted]))
  names(n)[n == 12]
}

# Yearly rate per 100,000: offenses from full-year agency-years over the population they serve.
rate_of <- function(rows, offs, full) {
  key <- paste(rows$ori, rows$year)
  fy <- rows[key %in% full, ]
  pop <- sum(fy$population[!duplicated(paste(fy$ori, fy$year))], na.rm = TRUE)
  if (pop > 0) round(sum(count_of(fy, offs)) / pop * 1e5, 1) else NA
}

# Share of the population served by NIBRS agencies that full-year reporters serve.
coverage_of <- function(cov, years, county = NULL) {
  c <- cov[cov$year >= years[1] & cov$year <= years[2], ]
  if (!is.null(county)) c <- c[c$county %in% county, ]
  all <- sum(c$pop_agencies)
  if (all > 0) round(sum(c$pop_full_year) / all * 100, 1) else NA
}

in_years <- function(rows, years) rows[rows$year >= years[1] & rows$year <= years[2], ]
in_county <- function(am, county) if (is.null(county)) am else am[am$county %in% county, ]

# Headline figures for the state, or for one county.
vo_kpis <- function(am, cov, years, offs, county = NULL) {
  scope <- in_county(am, county)
  sel <- in_years(scope, years)
  # Last 24 months of data, counting only agencies that submitted all 24, so new reporters can't look like a rise.
  months <- sort(unique(am$month))
  last24 <- tail(months, 24)
  win <- scope[scope$month %in% last24, ]
  n24 <- table(win$ori[win$submitted])
  w <- win[win$ori %in% names(n24)[n24 == 24], ]
  last12 <- sum(count_of(w[w$month %in% tail(months, 12), ], offs))
  prev12 <- sum(count_of(w[!w$month %in% tail(months, 12), ], offs))
  list(total = sum(count_of(sel, offs)),
       rate = rate_of(sel, offs, full_years(am)),
       coverage_pct = coverage_of(cov, years, county),
       last12 = last12, prev12 = prev12,
       change_pct = if (prev12 > 0) round((last12 / prev12 - 1) * 100, 1) else NA,
       agencies24 = sum(n24 == 24),
       window_start = last24[1], window_end = tail(last24, 1))
}

# Most common offense type among `offs` in these rows, or "None".
top_offense <- function(rows, offs) {
  if (!length(offs)) return("None")
  n <- colSums(rows[, offs, drop = FALSE])
  if (max(n) > 0) offs[which.max(n)] else "None"
}

# One row per county, most offenses first. Statewide agencies are left out.
county_table <- function(am, cov, years, offs) {
  sel <- in_years(am, years)
  sel <- sel[!is.na(sel$county) & sel$county != STATEWIDE, ]
  full <- full_years(am)
  last_year <- cov[cov$year == years[2], c("county", "agencies", "agencies_full_year")]
  out <- sel |>
    group_by(county) |>
    group_modify(function(v, key) tibble(offenses = sum(count_of(v, offs)), rate = rate_of(v, offs, full),
                                         top_offense = top_offense(v, offs))) |>
    ungroup() |>
    left_join(last_year, by = "county") |>
    mutate(agencies = coalesce(agencies, 0L), full_agencies = coalesce(agencies_full_year, 0L),
           coverage_pct = vapply(county, function(c) coverage_of(cov, years, c), numeric(1))) |>
    arrange(desc(offenses), county)
  out[, c("county", "offenses", "rate", "top_offense", "full_agencies", "agencies", "coverage_pct")]
}

# Months of the selected years, up to the last month of data.
months_of <- function(am, years) {
  m <- format(seq(as.Date(paste0(years[1], "-01-01")), as.Date(paste0(years[2], "-12-01")), by = "month"), "%Y-%m")
  m[m <= max(am$month)]
}

# Offenses per month (total and by type) and agencies reporting per month, statewide or for one county.
monthly_counts <- function(am, years, offs, county = NULL) {
  months <- months_of(am, years)
  scope <- in_county(am, county)
  scope <- scope[scope$month %in% months, ]
  by_month <- function(x) as.vector(tapply(x, factor(scope$month, months), sum, default = 0))
  by_offense <- do.call(rbind, lapply(offs, function(o) data.frame(month = months, offense = o, offenses = by_month(scope[[o]]))))
  list(total = data.frame(month = months, offenses = by_month(count_of(scope, offs)), agencies = by_month(scope$submitted)),
       by_offense = by_offense)
}

quarterly_counts <- function(total) {
  total |>
    mutate(quarter = paste0(substr(month, 1, 4), " Q", (as.integer(substr(month, 6, 7)) - 1) %/% 3 + 1)) |>
    group_by(quarter) |>
    summarise(offenses = sum(offenses))
}

# Offenses of each chosen type in one county, with shares, largest first.
offense_mix <- function(am, years, offs, county) {
  sel <- in_years(in_county(am, county), years)
  n <- vapply(offs, function(o) sum(sel[[o]]), numeric(1))
  out <- data.frame(offense = offs, offenses = n, share = if (sum(n)) round(n / sum(n) * 100, 1) else 0)
  out <- out[order(-out$offenses), ]
  rownames(out) <- NULL
  out
}

# One row per agency in a county: population (latest selected year), months reported, offenses.
agency_table <- function(am, years, offs, county) {
  possible <- length(months_of(am, years))
  sel <- in_years(am[am$county %in% county, ], years)
  if (!nrow(sel)) return(NULL)
  out <- sel |>
    arrange(month) |>
    group_by(ori) |>
    summarise(agency = last(agency), population = last(population), months = sum(submitted),
              offenses = sum(count_of(pick(everything()), offs)),
              across(all_of(OFFENSES), sum)) |>
    mutate(possible = possible,
           # The FBI names a county sheriff's office after the county; its ORI ends in 0000 (for example IL0720000).
           agency = ifelse(grepl("^IL[0-9]{3}0000$", ori), paste(agency, "County Sheriff"), agency)) |>
    arrange(desc(offenses), agency)
  out
}

# ETS(error, trend, season) in words.
form_words <- function(form) {
  m <- regmatches(form, regexec("ETS\\((\\w+),(\\w+),(\\w+)\\)", form))[[1]]
  if (!length(m)) return("")
  trend <- c(N = "no trend", A = "a trend", Ad = "a damped trend")[m[3]]
  season <- c(N = "no yearly pattern", A = "a yearly pattern of fixed size", M = "a yearly pattern that grows with the level")[m[4]]
  paste0("Exponential smoothing with ", trend, " and ", season, ".")
}

plain_rule <- function(rule) if (grepl("last year", rule)) "same month last year" else "same as last month"
