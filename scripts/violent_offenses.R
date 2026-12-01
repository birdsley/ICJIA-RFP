# Reported Violent Offenses (NIBRS): read → check → coverage → aggregate → suppress.
# Sourced by notebook.qmd (run from the project folder). Defines:
#   vo_agencies  one row per agency-year: county, population, months reported, offenses
#   vo_off       one row per violent offense record (with the number it counts for)
#   vo_vic       one row per victim of a violent crime against persons
#   vo_out$agency_month  agency x month counts, for forecast.ipynb (forecasting and reporting checks)
#   vo_checks    data-quality results (hard failures block publishing)
#   vo_out       named list of public tables → dashboard/violent-offenses/data/<name>.csv
#   vo_notes     facts the dashboard must state
#
# Source: FBI Crime Data Explorer, "Crime Incident-Based Data by State", Illinois, one zip per year
# (data/raw/IL-<year>.zip, read in place, never unzipped or edited).
#
# The RFP's key rule: never let a change in *who reports* look like a change in *offenses*.
# Counts use every reporting agency; rates use only agencies that reported all 12 months,
# over the population those agencies serve.
#
# Counting follows FBI convention: crimes against persons count one offense per victim;
# robbery (a crime against property) counts one per offense record.

vo_zips <- sort(list.files("data/raw", "^IL-\\d{4}\\.zip$", full.names = TRUE))
if (length(vo_zips) == 0) stop("No NIBRS files (IL-<year>.zip) in data/raw. See docs/data-sources.md.")

# Read only `cols` from one table inside a year's zip. Column names are lower-cased
# because the 2020 file uses upper case.
read_nibrs <- function(zip, table, cols) {
  inner <- grep(paste0("(^|/)", table, "$"), unzip(zip, list = TRUE)$Name, value = TRUE, ignore.case = TRUE)
  if (length(inner) != 1) stop(basename(zip), ": expected one ", table, ", found ", length(inner))
  header <- names(suppressMessages(readr::read_csv(unz(zip, inner), n_max = 0, show_col_types = FALSE)))
  keep <- header[tolower(header) %in% cols]
  missing <- setdiff(cols, tolower(keep))
  if (length(missing)) stop(basename(zip), " ", table, " is missing columns: ", toString(missing))
  d <- suppressMessages(readr::read_csv(unz(zip, inner), col_select = all_of(keep),
                                        col_types = readr::cols(.default = "c"), progress = FALSE))
  setNames(d, tolower(names(d)))
}

offense_list <- readr::read_csv("data/reference/nibrs_violent_offenses.csv", col_types = "ccl") |> filter(include)

one_year <- function(zip) {
  types <- read_nibrs(zip, "NIBRS_OFFENSE_TYPE.csv", c("offense_code", "crime_against"))
  # 2020 offenses carry offense_type_id instead of offense_code
  off_cols <- names(readr::read_csv(unz(zip, grep("NIBRS_OFFENSE.csv$", unzip(zip, list = TRUE)$Name, value = TRUE,
                                                     ignore.case = TRUE)), n_max = 0, show_col_types = FALSE))
  if ("offense_code" %in% tolower(off_cols)) {
    off <- read_nibrs(zip, "NIBRS_OFFENSE.csv", c("offense_id", "incident_id", "offense_code"))
  } else {
    map <- read_nibrs(zip, "NIBRS_OFFENSE_TYPE.csv", c("offense_type_id", "offense_code"))
    off <- read_nibrs(zip, "NIBRS_OFFENSE.csv", c("offense_id", "incident_id", "offense_type_id")) |>
      left_join(map, by = "offense_type_id") |> select(-offense_type_id)
  }
  inc <- read_nibrs(zip, "NIBRS_incident.csv", c("data_year", "incident_id", "agency_id", "incident_date"))
  ag  <- read_nibrs(zip, "agencies.csv", c("agency_id", "ori", "pub_agency_name", "agency_type_name",
                                           "population", "county_name", "nibrs_start_date"))
  months <- read_nibrs(zip, "NIBRS_month.csv", c("agency_id", "month_num")) |> distinct()

  off_v <- off |> inner_join(offense_list, by = "offense_code") |> left_join(types, by = "offense_code")
  vo_link <- read_nibrs(zip, "NIBRS_VICTIM_OFFENSE.csv", c("victim_id", "offense_id")) |>
    semi_join(off_v, by = "offense_id")
  vic <- read_nibrs(zip, "NIBRS_VICTIM.csv", c("victim_id", "age_num", "age_id", "sex_code", "race_id", "ethnicity_id")) |>
    semi_join(vo_link, by = "victim_id")
  race <- read_nibrs(zip, "REF_RACE.csv", c("race_id", "race_desc"))
  eth  <- read_nibrs(zip, "NIBRS_ETHNICITY.csv", c("ethnicity_id", "ethnicity_name"))

  list(
    year = as.integer(sub("^IL-(\\d{4})\\.zip$", "\\1", basename(zip))),
    months = months,
    n_incidents = nrow(inc), dup_incidents = sum(duplicated(inc$incident_id)),
    orphan_offenses = sum(!off$incident_id %in% inc$incident_id),
    unknown_codes = setdiff(unique(off$offense_code), types$offense_code),
    # Every agency seen this year: in agencies.csv, in monthly submissions, or on an incident.
    agencies = ag |>
      full_join(count(months, agency_id, name = "months_reported"), by = "agency_id") |>
      full_join(distinct(inc, agency_id), by = "agency_id") |>
      mutate(in_agency_table = agency_id %in% ag$agency_id),
    off = off_v |>
      left_join(count(vo_link, offense_id, name = "victims"), by = "offense_id") |>
      left_join(select(inc, incident_id, agency_id, incident_date, data_year), by = "incident_id") |>
      mutate(counted = ifelse(crime_against == "Person", coalesce(victims, 0L), 1L)),
    vic = vic |>
      inner_join(vo_link, by = "victim_id", relationship = "many-to-many") |>
      inner_join(select(off_v, offense_id, incident_id, offense, crime_against), by = "offense_id") |>
      filter(crime_against == "Person") |>
      left_join(select(inc, incident_id, agency_id), by = "incident_id") |>
      left_join(race, by = "race_id") |> left_join(eth, by = "ethnicity_id")
  )
}

vo_years <- lapply(vo_zips, one_year)
yrs <- vapply(vo_years, `[[`, 0L, "year")

il_counties <- readr::read_csv("data/reference/il_counties.csv", col_types = "iicc")

vo_agencies <- bind_rows(lapply(vo_years, function(y) mutate(y$agencies, year = y$year))) |>
  # An agency missing from one year's agencies.csv borrows its details from its nearest other year.
  arrange(agency_id, year) |> group_by(agency_id) |>
  tidyr::fill(ori, pub_agency_name, agency_type_name, population, county_name, nibrs_start_date, .direction = "downup") |>
  ungroup() |>
  mutate(population = as.numeric(population), months_reported = coalesce(months_reported, 0L),
         # Home county: Illinois ORIs encode it (IL016xxxx = county #16, Cook). Others use the first county listed.
         ori_number = suppressWarnings(as.integer(ifelse(grepl("^IL\\d{3}", ori), substr(ori, 3, 5), NA))),
         first_key = gsub("[^A-Z]", "", toupper(sub(",.*$", "", county_name))),
         full_year = months_reported == 12) |>
  left_join(select(il_counties, ori_number = county_number, ori_county = county), by = "ori_number") |>
  left_join(select(il_counties, first_key = key, first_county = county), by = "first_key") |>
  # Statewide agencies (State Police, other state agencies) have no county; keep them out of county views.
  mutate(county = ifelse(county_name %in% "NOT SPECIFIED", "Statewide agency", coalesce(ori_county, first_county, "Not specified"))) |>
  select(-ori_number, -first_key, -ori_county, -first_county)

vo_off <- bind_rows(lapply(vo_years, function(y) mutate(y$off, year = y$year))) |>
  left_join(select(vo_agencies, year, agency_id, county, full_year), by = c("year", "agency_id"))

vo_vic <- bind_rows(lapply(vo_years, function(y) mutate(y$vic, year = y$year))) |>
  distinct(year, victim_id, offense, .keep_all = TRUE) |>   # one row per victim per offense type
  mutate(age = suppressWarnings(as.integer(age_num)),
         age = ifelse(age_id %in% c("1", "2", "3"), 0L, age),   # under 1 year old
         age_group = as.character(cut(age, c(-Inf, 17, 24, 34, 44, 54, 64, Inf),
                                      c("Under 18", "18-24", "25-34", "35-44", "45-54", "55-64", "65+"))),
         age_group = coalesce(age_group, "Unknown"),
         sex = recode(sex_code, M = "Male", F = "Female", .default = "Unknown", .missing = "Unknown"),
         race = coalesce(race_desc, "Unknown"),
         ethnicity = ifelse(is.na(ethnicity_name) | ethnicity_name %in% c("Not Specified", "Unknown"), "Unknown", ethnicity_name))

# --- checks ---
vo_checks <- bind_rows(
  bind_rows(lapply(vo_years, function(y) bind_rows(
    check_row(paste(y$year, "incident ids unique"), "hard", y$dup_incidents == 0, paste(y$dup_incidents, "duplicates")),
    check_row(paste(y$year, "every offense belongs to an incident"), "hard", y$orphan_offenses == 0, paste(y$orphan_offenses, "orphans")),
    check_row(paste(y$year, "every offense code is in the code table"), "hard", length(y$unknown_codes) == 0, toString(y$unknown_codes))
  ))),
  check_row("every agency is described in some year's agencies.csv", "hard", !anyNA(vo_agencies$ori),
            toString(unique(vo_agencies$agency_id[is.na(vo_agencies$ori)]))),
  check_row("every agency is in its own year's agencies.csv", "soft", all(vo_agencies$in_agency_table),
            with(filter(vo_agencies, !in_agency_table), toString(paste(year, pub_agency_name)))),
  check_row("one file per year, no gaps", "hard", all(diff(yrs) == 1), toString(yrs)),
  check_row("violent offense list codes exist in NIBRS", "hard",
            all(offense_list$offense_code %in% vo_off$offense_code | !offense_list$include)),
  check_row("person offenses have at least one victim", "soft",
            !any(vo_off$crime_against == "Person" & vo_off$counted == 0),
            sprintf("%d person offenses with no linked victim (counted as 0)",
                    sum(vo_off$crime_against == "Person" & vo_off$counted == 0))),
  check_row("incident date within the file's year", "soft",
            mean(substr(vo_off$incident_date, 1, 4) == as.character(vo_off$year), na.rm = TRUE) > 0.99,
            sprintf("%.1f%% of violent offenses dated outside their file year (late reports)",
                    100 * mean(substr(vo_off$incident_date, 1, 4) != as.character(vo_off$year), na.rm = TRUE))),
  check_row("full-year reporters have a population", "soft",
            !any(vo_agencies$full_year & (is.na(vo_agencies$population))),
            sprintf("%d full-year agency-years with no population",
                    sum(vo_agencies$full_year & is.na(vo_agencies$population)))),
  check_row("assigned county is one the FBI lists for the agency", "soft",
            all(mapply(function(cty, listed) grepl(gsub("[^A-Z]", "", toupper(cty)), gsub("[^A-Z,]", "", toupper(listed)), fixed = TRUE),
                       vo_agencies$county, coalesce(vo_agencies$county_name, ""))[!vo_agencies$county %in% c("Not specified", "Statewide agency")]),
            "home county comes from the ORI code; multi-county agencies count fully in their home county"),
  check_row("every local agency has a county", "soft", !any(vo_agencies$county == "Not specified"),
            with(filter(vo_agencies, county == "Not specified") |> distinct(pub_agency_name), toString(pub_agency_name))),
  check_row("agencies with offenses also have monthly submissions", "soft",
            nrow(anti_join(distinct(vo_off, year, agency_id), filter(vo_agencies, months_reported > 0), by = c("year", "agency_id"))) == 0)
)

# --- coverage: who reported, and how much of Illinois they serve (shown next to every trend) ---
coverage <- function(d, ...) d |>
  group_by(year, ...) |>
  summarise(agencies = n(), agencies_reporting = sum(months_reported > 0), agencies_full_year = sum(full_year),
            pop_agencies = sum(population, na.rm = TRUE),
            pop_full_year = sum(population[full_year], na.rm = TRUE), .groups = "drop") |>
  mutate(pct_pop_full_year = pop_full_year / pop_agencies)

offense_count <- function(d, ...) d |>
  group_by(year, ...) |>
  summarise(offenses = sum(counted), incidents = n_distinct(incident_id),
            offenses_full_year = sum(counted[full_year %in% TRUE]), .groups = "drop")

vo_out <- list(
  coverage_by_year   = coverage(vo_agencies),
  coverage_by_county = coverage(vo_agencies, county),
  by_year_offense    = bind_rows(offense_count(vo_off, offense),
                                 offense_count(vo_off) |> mutate(offense = "All violent offenses")) |>
    left_join(select(coverage(vo_agencies), year, pop_full_year), by = "year") |>
    mutate(rate_per_100k_full_year = offenses_full_year / pop_full_year * 1e5),
  by_county_offense  = bind_rows(offense_count(vo_off, county, offense),
                                 offense_count(vo_off, county) |> mutate(offense = "All violent offenses")) |>
    left_join(select(coverage(vo_agencies, county), year, county, pop_full_year), by = c("year", "county")) |>
    mutate(rate_per_100k_full_year = ifelse(pop_full_year > 0, offenses_full_year / pop_full_year * 1e5, NA)),
  by_month           = vo_off |> mutate(month = substr(incident_date, 1, 7)) |>
    filter(substr(month, 1, 4) == as.character(year)) |> count(year, month, offense, wt = counted, name = "offenses"),
  by_agency          = vo_agencies |>
    left_join(offense_count(vo_off, agency_id), by = c("year", "agency_id")) |>
    transmute(year, ori, agency = pub_agency_name, agency_type = agency_type_name, county, population,
              nibrs_start_date, months_reported, offenses = coalesce(offenses, 0L)),
  victims_demo       = count(vo_vic, year, offense, sex, age_group, race, ethnicity, name = "n"),
  # One row per agency-month: submitted = the agency sent NIBRS data for that month (zero offenses is a
  # real zero only then). One column per offense. Same month rule as by_month (incident month in file year).
  agency_month       = bind_rows(lapply(vo_years, function(y) mutate(y$months, year = y$year, submitted = TRUE))) |>
    mutate(month = sprintf("%d-%02d", year, as.integer(month_num))) |>
    full_join(vo_off |> mutate(month = substr(incident_date, 1, 7)) |> filter(substr(month, 1, 4) == as.character(year)) |>
                count(year, agency_id, month, offense, wt = counted) |>
                tidyr::pivot_wider(names_from = offense, values_from = n, values_fill = 0),
              by = c("year", "agency_id", "month")) |>
    mutate(submitted = coalesce(submitted, FALSE), across(any_of(unique(offense_list$offense)), ~ coalesce(.x, 0L))) |>
    left_join(select(vo_agencies, year, agency_id, ori, agency = pub_agency_name, county, population), by = c("year", "agency_id")) |>
    mutate(total = as.integer(rowSums(across(any_of(unique(offense_list$offense)))))) |>
    select(year, month, ori, agency, county, population, submitted, any_of(unique(offense_list$offense)), total) |>
    arrange(ori, month)
)

# Output integrity, before suppression.
total <- sum(vo_off$counted)
vo_checks <- bind_rows(vo_checks,
  chk_reconcile(sum(filter(vo_out$by_year_offense, offense != "All violent offenses")$offenses), total, "by_year_offense = source"),
  chk_reconcile(sum(filter(vo_out$by_year_offense, offense == "All violent offenses")$offenses), total, "all-violent row = source"),
  chk_reconcile(sum(filter(vo_out$by_county_offense, offense != "All violent offenses")$offenses), total, "by_county_offense = source"),
  chk_reconcile(sum(vo_out$by_agency$offenses), total, "by_agency = source"),
  chk_reconcile(sum(vo_out$victims_demo$n), nrow(vo_vic), "victims_demo = victim records")
)

# Victim breakdowns are the only person-level tables; hide small cells there.
vo_out$victims_demo <- suppress_small(vo_out$victims_demo, below = SUPPRESS_BELOW)

vo_notes <- c(
  years = paste(range(yrs), collapse = "-"),
  offense_definition = paste(unique(offense_list$offense), collapse = "; "),
  counting_rule = "crimes against persons: one per victim; robbery: one per offense",
  rate_rule = "rates use only agencies reporting all 12 months, over the population they serve"
)
