# Deaths in Custody: read → check → standardize → aggregate → suppress.
# Sourced by notebook.qmd (run from the project folder). Defines:
#   dic_src        the source sheet as received (renamed columns only)
#   dic            records used for the dashboard, with standardized categories
#   dic_checks     data-quality results (hard failures block publishing)
#   dic_issues     record-level discrepancy log for ICJIA (record_id, issue)
#   dic_out        named list of public tables → dashboard/deaths-in-custody/data/<name>.csv
#   dic_notes      facts the dashboard must state (data through, exclusions, ...)
#
# Source: ICJIA RDCA public dataset (xlsx, sheet "Reports"). The source is never edited;
# every change made here is either a recode from data/reference/dic_recodes.csv or a logged exclusion.

dic_names <- c(                              # name used in code = source column
  record_id = "ICJIA Report Identifier",
  agency    = "Responsible Agency",
  agency_type = "Agency Type",
  incident_date = "Incident Date",
  death_date = "Date of Death",
  death_time = "Time of Death",
  age       = "Decedent Age at Death",
  sex       = "Decedent Sex",
  race      = "Decedent Race",
  ethnicity = "Decedent Ethnicity",
  location  = "Type of Location Where Event Causing Death Occurred",
  manner    = "Manner of Death",
  narrative = "Narrative Description: Details of Circumstances Leading to Death"
)
dic_recoded <- c("agency_type", "sex", "race", "ethnicity", "location", "manner")
# deaths.csv keeps the record ID, date of death and narrative: the facility view lists each death, and ICJIA's
# public file already carries all three (ICJIA redacts names in narratives). Nothing else person-level leaves.
dic_never_publish <- c("death_time", "incident_date", "decedent_last_name", "decedent_first_name")

dic_file <- latest_raw("dic")
dic_src <- readxl::read_excel(dic_file, sheet = "Reports", guess_max = 10000)

cols_ok <- chk_columns(dic_src, dic_names)
if (!cols_ok$pass) stop("Deaths in custody file ", basename(dic_file), ": ", cols_ok$detail,
                        ". Update dic_names in scripts/deaths_in_custody.R. Columns in file: ", toString(names(dic_src)))
dic_src <- dic_src |>
  rename(all_of(dic_names)) |>
  mutate(across(c(incident_date, death_date), as.Date), year = as.integer(format(death_date, "%Y")))

# --- record-level issues: logged for ICJIA, by record id ---
issue <- function(rows, text) tibble(record_id = dic_src$record_id[rows], issue = rep(text, length(rows)))
blank <- is.na(dic_src$record_id) & rowSums(!is.na(select(dic_src, -record_id, -year))) == 0
test  <- grepl("test agency", dic_src$agency, ignore.case = TRUE)
dic_issues <- bind_rows(
  if (any(blank)) tibble(record_id = NA_real_, issue = sprintf("%d completely blank rows in source; excluded", sum(blank))),
  issue(which(test), "test record (agency name contains 'Test Agency'); excluded"),
  issue(which(!blank & is.na(dic_src$death_date)), "no date of death; excluded from time-based views"),
  issue(which(dic_src$incident_date > dic_src$death_date), "incident date after date of death (possible typo)"),
  issue(which(dic_src$age < 14), "age under 14; confirm (0 may mean missing)"),
  issue(which(!blank & is.na(dic_src$agency)), "no responsible agency"),
  issue(which(!blank & is.na(dic_src$manner)), "manner of death not reported")
)

# --- standardize categories through the editable lookup table ---
recodes <- readr::read_csv("data/reference/dic_recodes.csv", col_types = "ccc")
dic <- dic_src[!blank & !test, ]
unmapped <- character()
for (col in dic_recoded) {
  map <- filter(recodes, column == col)
  raw <- ifelse(is.na(dic[[col]]), "(missing)", as.character(dic[[col]]))
  new <- setdiff(unique(raw), map$raw)
  if (length(new)) unmapped <- c(unmapped, paste0(col, ": ", new))
  dic[[col]] <- map$standard[match(raw, map$raw)]
}
if (length(unmapped)) stop("New category values in ", basename(dic_file), ": ", toString(unmapped),
                           ". Add each to data/reference/dic_recodes.csv with its standard label, then rerun.")
# One row per source agency name: standard facility name, town, county, approximate coordinates.
facilities <- readr::read_csv("data/reference/dic_facilities.csv", col_types = "ccccddc")
dic <- left_join(dic, select(facilities, agency, facility, county, lat, lon), by = "agency") |>
  mutate(age_group = as.character(cut(age, c(-Inf, 17, 24, 34, 44, 54, 64, Inf),
                                      c("Under 18", "18-24", "25-34", "35-44", "45-54", "55-64", "65+"))),
         age_group = coalesce(age_group, "Unknown"),
         agency = coalesce(agency, "Unknown"),
         facility = coalesce(facility, agency))
dated <- filter(dic, !is.na(death_date))

dic_checks <- bind_rows(
  cols_ok,
  chk_unique(dic, "record_id"),
  check_row("every record has an id", "hard", !anyNA(dic$record_id)),
  check_row("every category value is in dic_recodes.csv", "hard", TRUE),
  chk_range(dic, "death_date", as.Date("2016-01-01"), Sys.Date()),
  chk_range(dic, "age", 0, 110),
  check_row("no test records in source", "soft", !any(test), sprintf("%d excluded", sum(test))),
  check_row("every record has a date of death", "soft", !anyNA(dic$death_date),
            sprintf("%d without a date are excluded from time-based views", sum(is.na(dic$death_date)))),
  mutate(chk_order(dic, "incident_date", "death_date"), level = "soft"),   # not published, so log, don't block
  check_row("manner of death reported", "soft", !any(dic$manner == "Not reported"),
            sprintf("%d not reported (%.0f%%)", sum(dic$manner == "Not reported"), 100 * mean(dic$manner == "Not reported"))),
  check_row("every agency is in dic_facilities.csv", "hard", all(na.omit(dic$agency[dic$agency != "Unknown"]) %in% facilities$agency),
            toString(setdiff(dic$agency, c(facilities$agency, "Unknown")))),
  check_row("every facility has a location", "soft", !anyNA(dic$lat),
            sprintf("%d records (%s) have no map location", sum(is.na(dic$lat)),
                    toString(unique(dic$facility[is.na(dic$lat)]))))
)

# Reconcile annual totals with ICJIA's published annual reports (data/reference/dic_published_totals.csv).
published <- readr::read_csv("data/reference/dic_published_totals.csv", col_types = "ii")
if (nrow(published) > 0) {
  ours <- count(dated, year, name = "ours") |> inner_join(published, by = "year")
  dic_checks <- bind_rows(dic_checks, bind_rows(Map(function(y, a, e) mutate(chk_reconcile(a, e, paste(y, "total")), level = "soft"),
                                                    ours$year, ours$ours, ours$total)))
} else {
  dic_checks <- bind_rows(dic_checks, check_row("reconcile: published annual totals", "soft", FALSE,
                                                "not run: data/reference/dic_published_totals.csv is empty"))
}

# --- public tables: aggregated counts only (records with a date of death) ---
dic_out <- list(
  by_year   = count(dated, year, agency_type, location, name = "n"),
  by_demo   = count(dated, year, sex, race, ethnicity, age_group, name = "n"),
  by_manner = count(dated, year, agency_type, manner, name = "n"),
  by_agency = count(dated, year, agency_type, facility, name = "n"),
  by_county = count(filter(dated, !is.na(county)), year, county, name = "n")
)

# Record-level table for the interactive dashboard: one row per person, no identifiers or narrative.
dic_out$deaths <- dated |>
  transmute(record_id = as.integer(record_id), year, death_date, facility, agency_type, manner, location, age, age_group,
            sex, race, ethnicity, county, lat, lon, narrative = trimws(gsub("\\s+", " ", narrative)))

# Output integrity, checked before suppression.
dic_checks <- bind_rows(dic_checks, bind_rows(lapply(names(dic_out), function(nm) bind_rows(
  chk_no_identifiers(dic_out[[nm]], dic_never_publish, nm),
  if (nm == "deaths") chk_reconcile(nrow(dic_out$deaths), nrow(dated), "deaths covers all dated records")
  else if (nm != "by_county") chk_reconcile(sum(dic_out[[nm]]$n), nrow(dated), paste(nm, "covers all dated records"))
))))

# Small cells hidden in every breakdown finer than statewide totals by agency type and location.
for (nm in setdiff(names(dic_out), c("by_year", "deaths"))) dic_out[[nm]] <- suppress_small(dic_out[[nm]], below = SUPPRESS_BELOW)

last <- max(dated$death_date)
dic_notes <- c(
  data_through = format(last),
  partial_year = if (format(last, "%m-%d") != "12-31") format(last, "%Y") else "",
  records_in_source = sum(!blank),
  records_excluded_test = sum(test),
  records_without_death_date = sum(is.na(dic$death_date)),
  records_published = nrow(dated)
)
