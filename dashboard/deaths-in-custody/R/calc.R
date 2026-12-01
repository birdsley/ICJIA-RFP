# Calculations for the deaths in custody app, ported from the dash.calc blocks in prototype/index.html.
# Plain functions of the deaths table and the filter values, so tests can call them without Shiny.

library(dplyr)

read_deaths <- function(path = "data/deaths.csv") {
  readr::read_csv(path, show_col_types = FALSE)
}

# Deaths matching the sidebar filters, and one facility if given.
filter_deaths <- function(deaths, years, manners, types, facility = NULL) {
  keep <- deaths$year >= years[1] & deaths$year <= years[2] &
    deaths$manner %in% manners & deaths$agency_type %in% types
  if (!is.null(facility)) keep <- keep & deaths$facility == facility
  deaths[keep, ]
}

# Most common value and its count; ties go to the first name alphabetically.
mode_of <- function(x) {
  x <- x[!is.na(x)]
  if (!length(x)) return(list(name = "None", n = 0L))
  n <- table(x)
  n <- n[order(-n)]
  list(name = names(n)[1], n = as.integer(n[1]))
}

# The latest 12 months in the whole file vs the average 12 months before them.
# `sub` is the rows to count (already filtered by category or facility, not by year).
last12 <- function(deaths, sub) {
  end <- max(deaths$death_date)
  start <- seq(end, by = "-1 year", length.out = 2)[2] + 1
  months <- as.numeric(start - min(deaths$death_date)) / 30.4375
  n <- sum(sub$death_date >= start)
  avg <- sum(sub$death_date < start) / months * 12
  list(start = start, end = end, last12 = n, avg12 = round(avg, 1),
       change_pct = if (avg > 0) round((n / avg - 1) * 100, 1) else NA)
}

overview_kpis <- function(deaths, years, manners, types) {
  in_cats <- filter_deaths(deaths, range(deaths$year), manners, types)
  sel <- filter_deaths(deaths, years, manners, types)
  w <- last12(deaths, in_cats)
  top <- mode_of(in_cats$manner[in_cats$death_date >= w$start])
  c(w, list(total = nrow(sel), top_manner = top$name, top_manner_n = top$n,
            median_age = if (nrow(sel)) median(sel$age, na.rm = TRUE) else NA,
            unmapped = sum(is.na(sel$lat))))
}

facility_kpis <- function(deaths, facility, years, manners, types) {
  all <- deaths[deaths$facility == facility, ]
  in_cats <- filter_deaths(all, range(deaths$year), manners, types)
  county <- mode_of(all$county)$name
  c(last12(deaths, in_cats),
    list(facility = facility, agency_type = mode_of(all$agency_type)$name,
         county = if (county == "None") "unknown" else county,
         total = sum(in_cats$year >= years[1] & in_cats$year <= years[2])))
}

# One row per facility, most deaths first.
facility_table <- function(sel) {
  sel |>
    group_by(facility) |>
    summarise(deaths = n(), top_manner = mode_of(manner)$name, agency_type = mode_of(agency_type)$name,
              last_death = max(death_date), lat = first(lat), lon = first(lon)) |>
    arrange(desc(deaths), facility)
}

# Counts and shares for one field, largest first, "Unknown" last; `always` rows show even at 0.
demo_table <- function(sel, field, always = "Unknown") {
  x <- sel[[field]]
  x[is.na(x) | x == ""] <- "Unknown"
  cats <- union(unique(x), always)
  out <- data.frame(category = cats, deaths = as.vector(table(factor(x, cats))))
  out <- out[order(out$category == "Unknown", -out$deaths), ]
  out$share <- if (nrow(sel)) round(out$deaths / nrow(sel) * 100, 1) else 0
  rownames(out) <- NULL
  out
}

# Deaths per month in the selected years, up to the last month in the data; months with none are 0.
monthly_counts <- function(sel, years, last_month, manners) {
  months <- format(seq(as.Date(paste0(years[1], "-01-01")), as.Date(paste0(years[2], "-12-01")), by = "month"), "%Y-%m")
  months <- months[months <= last_month]
  m <- factor(format(sel$death_date, "%Y-%m"), months)
  by_manner <- as.data.frame(table(month = m, manner = factor(sel$manner, manners)), stringsAsFactors = FALSE)
  list(total = data.frame(month = months, deaths = as.vector(table(m))),
       by_manner = rename(by_manner, deaths = Freq))
}

quarterly_counts <- function(total) {
  total |>
    mutate(quarter = paste0(substr(month, 1, 4), " Q", (as.integer(substr(month, 6, 7)) - 1) %/% 3 + 1)) |>
    group_by(quarter) |>
    summarise(deaths = sum(deaths))
}
