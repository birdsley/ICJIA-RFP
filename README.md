# ICJIA Justice Counts dashboards: data and dashboard work

This repository holds the technical work for our response to the ICJIA RFP *Criminal Legal System Dashboard Development and Technical Support* (`docs/ICJIA_RFP_Justice_Counts_Dashboards.pdf`). It covers two dashboards, both built in R Shiny as the RFP requires:

1. Deaths in Custody: a redesign and validation of ICJIA's current Tableau dashboard.
2. Reported Violent Offenses: a new dashboard built on NIBRS data, with a three-month forecast.

Our team handles data validation, the dashboards, documentation, and handoff. The partner team handles criminal justice interpretation, the PI role, IRB, and budget. Tableau was used only for design mockups.

Key dates: proposal due 2026-12-31; work runs 2027-03-01 to 2027-08-16.

Everything needed to rebuild the outputs and run both dashboards is in this repository, including the raw data.

## Quick start

```sh
git clone https://github.com/birdsley/ICJIA-RFP.git
cd ICJIA-RFP
make setup   # once: installs the pinned R packages and registers the R kernel for Jupyter
make all     # rebuilds every CSV from data/raw/ and runs all tests (about 2 minutes)
make dic     # opens the deaths in custody dashboard in your browser
make vo      # opens the violent offenses dashboard in your browser
```

The CSVs the dashboards read are committed, so `make dic` and `make vo` work right after `make setup`. Press Ctrl+C in the terminal to stop an app.

## What you need

Tested on macOS with R 4.6.2. Everything is free and open source; nothing needs an account, an API key or a map service.

| Tool | Why | How to get it (Mac) |
|---|---|---|
| R 4.6 or later | runs the pipeline, tests and dashboards | `brew install --cask r`, or https://cran.r-project.org |
| renv (R package) | installs the exact package versions in `renv.lock` | `Rscript -e 'install.packages("renv")'` |
| Python 3 with Jupyter | runs the two notebooks | `pip install jupyter` |
| make | runs the steps in `Makefile` | `xcode-select --install` |
| git | gets the repository | comes with `xcode-select --install` |

The first `make setup` downloads about 120 R packages from CRAN, so it needs internet and takes a few minutes. On Linux, some packages build from source and need the usual development libraries (curl, OpenSSL, libxml2). On Windows, use WSL, or run the commands in `Makefile` by hand.

## How the pieces fit

```
data/raw/  (source files)          data/reference/  (lookups we maintain)
      \                                  /
       notebook.ipynb  -- runs scripts/deaths_in_custody.R and scripts/violent_offenses.R
             |
             +--> dashboard/qa/checks.csv, dic_discrepancies.csv   (data-quality results)
             +--> dashboard/deaths-in-custody/data/*.csv
             +--> dashboard/violent-offenses/data/*.csv
                         |
                  forecast.ipynb  -- runs scripts/forecast_offenses.R
                         |
                         +--> dashboard/violent-offenses/forecast/*.csv
                                     |
       dashboard/deaths-in-custody/app.R      dashboard/violent-offenses/app.R
```

| Step | Command | Reads | Writes | Time |
|---|---|---|---|---|
| Install packages | `make setup` | `renv.lock` | `renv/library/` (not committed) | a few minutes, once |
| Clean and aggregate | `make data` | `data/raw/`, `data/reference/` | `dashboard/*/data/`, `dashboard/qa/` | about 30 s |
| Forecast | `make forecast` | `dashboard/violent-offenses/data/agency_month.csv` | `dashboard/violent-offenses/forecast/` | about 70 s |
| Test | `make test` | scripts, app code, committed CSVs | nothing | about 20 s |
| Both notebooks, then tests | `make all` | | | about 2 min |
| Run a dashboard | `make dic`, `make vo` | that app's folder only | nothing | |

`notebook.ipynb` does six things in order:

1. Runs the unit tests in `scripts/test_checks.R` and stops if any fail.
2. Runs `scripts/deaths_in_custody.R` and `scripts/violent_offenses.R`.
3. Shows every data-quality check. Hard checks would make a published number wrong; soft checks are things a person should review.
4. Shows exploratory charts and tables for both datasets.
5. Writes `dashboard/qa/checks.csv` and `dashboard/qa/dic_discrepancies.csv`.
6. Writes the dashboard CSVs, but only if every hard check passed. If one fails, the last cell stops with an error and the old CSVs stay in place.

`forecast.ipynb` runs the tests in `scripts/test_modeling.R`, then the backtest and forecast. See "Forecast" below. Both notebooks also save an HTML copy of the run in `dashboard/qa/` (not committed; `make data` and `make forecast` recreate them).

The scripts never write files; the notebooks do. You can also open either notebook in VS Code (Jupyter extension, **R** kernel) and choose Run All.

## The dashboards

Each app is self-contained: it reads only the files in its own folder, so a folder can be deployed on its own.

| File | What it is |
|---|---|
| `app.R` | the page layout and the server logic: filters, charts, maps, tables |
| `R/calc.R` | every calculation, as plain functions of the CSVs and the filter values (Shiny loads it automatically) |
| `tests/test_app.R` | tests of the calc functions against the figures below, plus a `shiny::testServer` run that opens each view |
| `data/`, `forecast/` | the CSVs the app reads, written by the notebooks |
| `illinois_counties.geojson` | county outlines for the map (the same file in both apps) |
| `prototype/` | the approved interactive prototype the app was built from (design reference only; it runs only inside Claude's artifact runtime) |

Deaths in custody (`dashboard/deaths-in-custody/`):

- Overview: KPI cards (total deaths; last 12 months against the average 12 months; most common manner of death in the last 12 months; median age), filters (year range, manner of death, agency type), a map with one circle per facility sized and shaded by deaths, deaths by month with a line per manner, and a facility table.
- Facility view, opened by clicking a circle or a facility name: KPI cards, deaths by quarter, deaths by sex and race, and one row per death with the report narrative.
- Check figures (2016 to 2026, all filters on): 1,505 deaths; last 12 months +23.3% (173 against an average of 140.3); natural causes 87 in the last 12 months; median age 55. Dixon Correctional Center: 130 deaths, all male; White 62, Black 55, Asian 1, Unknown 12; last 12 months −3.4% (12 against 12.4).

Reported violent offenses (`dashboard/violent-offenses/`):

- Offenses by county tab: KPI cards (reported offenses; rate per 100,000 per year; last 12 months against the 12 before; population covered by full-year reporters), filters (year range 2021 to 2025, default 2022 to 2025; offense type), a county map shaded by rate with counties that have no full-year reporter hatched and labeled, offenses by month with a strip of agencies reporting each month, and a county table.
- County view, opened by clicking a county: KPI cards, offenses by quarter with the reporting strip, offenses by type, and one row per agency.
- Three-month forecast tab: offense picker, model cards, the chart of reported counts with 2025 test forecasts and the next three months, the next-three-months table, the model comparison and a plain-language explanation.
- Check figures (2022 to 2025, all offenses): 134,331 reported offenses; 313.8 per 100,000 per year; 93.4% of population covered; last 12 months −13.2% (29,801 against 34,336, from 419 agencies). Cook: 72,431 at 375.9. Peoria: 6,459 at 924.0. Forecast for all violent offenses: ETS average miss 6.6% against 12.2% for the better simple rule, 80% range held 83.3%, reliable. Robbery: not reliable.

Design rules both apps follow:

- Every view shows its source, definitions, last-updated date and limitations (footer and notes under each chart).
- Every chart has a hover tooltip and a table alternative ("Show the numbers as a table"). Maps can be reached from the keyboard through their tables.
- Colors come from a colorblind-checked palette, and no meaning is carried by color alone: bars and legends carry text labels and counts.
- NIBRS figures say "reported offenses", and agency coverage sits next to every trend.
- The layout works at phone width: the filters move above the charts.
- Maps use county outlines only, with no tile layer, so nothing depends on an outside map service.

## Tests

`make test` runs all four test files. They must all pass before a change is committed.

| File | Checks |
|---|---|
| `scripts/test_checks.R` | the check and suppression functions in `scripts/checks.R` |
| `scripts/test_modeling.R` | month arithmetic and the consistent agency panel in `scripts/modeling.R` |
| `dashboard/deaths-in-custody/tests/test_app.R` | the deaths in custody check figures above, filters, and that both views open |
| `dashboard/violent-offenses/tests/test_app.R` | the violent offenses and forecast check figures above, filters, and that all three views open |

The notebooks also run their own checks on the data each time (`dashboard/qa/checks.csv`), and the deaths in custody totals are reconciled against ICJIA's published dashboard (`data/reference/dic_published_totals.csv`).

## Folder layout

```
README.md          this file: setup, workflow, data notes, decisions
CLAUDE.md          instructions for AI agents working in this repository
AGENTS.md          coding rules (ponytail)
Makefile           setup, data, forecast, test, all, dic and vo targets
notebook.ipynb     cleans, checks and aggregates both datasets; writes the dashboard CSVs
forecast.ipynb     backtest and three-month forecast of violent offenses
renv.lock          pinned R packages; renv/ and .Rprofile load them
_dependencies.R    a package the code needs but never loads by name (urca, used by fable's ARIMA models)
data/
  raw/             source files exactly as downloaded
  reference/       small lookup tables we maintain (recodes, facilities, counties, offense list, published totals)
scripts/
  checks.R              check and suppression functions shared by both datasets
  deaths_in_custody.R   reads, checks and aggregates the deaths file
  violent_offenses.R    reads, checks and aggregates the NIBRS files
  modeling.R            helpers for the forecast: month arithmetic, consistent agency panel
  forecast_offenses.R   backtest and three-month forecast
  test_checks.R, test_modeling.R   unit tests
dashboard/
  deaths-in-custody/    app.R, R/calc.R, tests/, data/, prototype/, illinois_counties.geojson
  violent-offenses/     app.R, R/calc.R, tests/, data/, forecast/, prototype/, illinois_counties.geojson
  qa/                   checks.csv and dic_discrepancies.csv (HTML runs of the notebooks land here too)
docs/
  ICJIA_RFP_Justice_Counts_Dashboards.pdf   the RFP
  requirements.md            every RFP requirement, with owner and status
  viz-plan.md                dashboard design plan and critique of the current ICJIA dashboard
  claude-code-shiny-prompt.md   the brief the Shiny apps were built from
```

## Setup details

`make setup` runs `renv::restore()`, which installs the packages in `renv.lock` into `renv/library/` inside the repository, not your main R library. R switches to that library through `.Rprofile` whenever it starts in this folder, so the notebooks, `Rscript` and the apps all use the pinned versions. It then runs `IRkernel::installspec()` so Jupyter can find R.

To add a package: `Rscript -e 'renv::install("name")'`, use it in the code, then `Rscript -e 'renv::snapshot()'` and commit `renv.lock`.

If Jupyter can't find the R kernel, run `Rscript -e 'IRkernel::installspec()'` from this folder.

## Deploying

Hosting is still an open question for ICJIA, and nothing has been deployed. Each app folder can be published on its own to shinyapps.io or Posit Connect with the `rsconnect` package:

```sh
Rscript -e 'renv::install("rsconnect")'
Rscript -e 'rsconnect::setAccountInfo(name = "<account>", token = "<token>", secret = "<secret>")'   # shinyapps.io
Rscript -e 'rsconnect::deployApp("dashboard/deaths-in-custody")'
Rscript -e 'rsconnect::deployApp("dashboard/violent-offenses")'
```

For Posit Connect, use `rsconnect::connectApiUser()` with the server URL and an API key instead of `setAccountInfo()`. Don't commit the `rsconnect/` folder it creates (it is in `.gitignore`). After a data update, run `make all` and deploy again.

## Working on this with an AI assistant

Point the assistant at this README first, then `CLAUDE.md` (project rules, scope, status) and `AGENTS.md` (coding rules). The project uses two writing and coding skills; in Claude Code, install them once:

```
/plugin marketplace add DietrichGebert/ponytail
/plugin install ponytail@ponytail
/plugin marketplace add conorbronsdon/avoid-ai-writing
/plugin install avoid-ai-writing@conorbronsdon-skills
```

The prototypes in `dashboard/*/prototype/` are the approved design; the live versions are at https://claude.ai/artifact/XJxAtUqneuHGYyGK9QB9ZM (deaths in custody) and https://claude.ai/artifact/6W1Dxgy4W3y49euAD2qzK5 (violent offenses). In them, each `dash.calc(...)` block is one table the page computes, and each maps to a function in that app's `R/calc.R`.

## Outputs

Outputs are aggregated counts, except `deaths.csv`. That file keeps one row per person because the dashboard filters on the fly and its facility view lists each death. It carries only fields ICJIA already publishes in its public file, including the narrative, which ICJIA redacts before publishing (names and other details appear as "[REDACTED]"). It drops incident dates and times of death. ICJIA should confirm it is comfortable showing narratives in the dashboard. `illinois_counties.geojson` in each app folder is the county outline used by the maps.

| File | One row per | Notes |
|---|---|---|
| `deaths-in-custody/data/deaths.csv` | person | ICJIA record ID, date, facility, agency type, manner, location type, age, sex, race, ethnicity, county, approximate lat/long, and the report narrative. No incident dates or times. Feeds the interactive dashboard. |
| `deaths-in-custody/data/by_year.csv` | year, agency type, location type | Not suppressed |
| `deaths-in-custody/data/by_demo.csv` | year, sex, race, ethnicity, age group | Suppressed |
| `deaths-in-custody/data/by_manner.csv` | year, agency type, manner of death | Suppressed |
| `deaths-in-custody/data/by_agency.csv` | year, agency type, facility | Suppressed |
| `deaths-in-custody/data/by_county.csv` | year, county | Only agencies mapped to a county; suppressed |
| `violent-offenses/data/coverage_by_year.csv` | year | Agencies listed, reporting, and reporting all 12 months; population covered |
| `violent-offenses/data/coverage_by_county.csv` | year, county | Same, by county |
| `violent-offenses/data/by_year_offense.csv` | year, offense | Offenses and incidents from all agencies; rate per 100k from full-year agencies |
| `violent-offenses/data/by_county_offense.csv` | year, county, offense | Same, by county |
| `violent-offenses/data/by_month.csv` | year, month, offense | All reporting agencies |
| `violent-offenses/data/by_agency.csv` | year, agency | Months reported, population, offenses |
| `violent-offenses/data/agency_month.csv` | agency, month | Whether the agency submitted that month, and offenses by type. Input to `forecast.ipynb` |
| `violent-offenses/forecast/forecast.csv` | offense, month | Next 3 months for the consistent agency panel, with 80% and 95% ranges |
| `violent-offenses/forecast/accuracy.csv` | offense, model | Backtest error for each model and the two naive rules |
| `violent-offenses/forecast/backtest.csv` | offense, model, forecast month | Every backtest forecast next to the actual count |
| `violent-offenses/forecast/summary.csv` | offense | ETS form, backtest error vs the best simple rule, and whether the series is reliable enough to show |
| `violent-offenses/forecast/series.csv` | offense, month | Monthly counts for the consistent agency panel, 2022 to 2025 |
| `violent-offenses/data/victims_demo.csv` | year, offense, sex, age group, race, ethnicity | Victims of crimes against persons; suppressed |
| `*/data/data_notes.csv` | key, value | Source files, MD5 hashes, run date, data-through date, exclusions |

"Suppressed" means counts from 1 to 9 are blanked and flagged in a `suppressed` column. The threshold is a placeholder until ICJIA confirms its rule (see Open questions).

## Data sources

Deaths in custody. ICJIA's public Reporting of Deaths in Custody Act dataset (`data/raw/dic_2026-07-28.xlsx`, sheet "Reports"), downloaded from https://icjia.illinois.gov/researchhub/datasets/death-in-custody-reports. One row per person who died. The data come from IDOC, the IDOC Jail and Detention Standards Unit, Illinois State Police, IDJJ, and agencies using ICJIA's online form. Legal basis: 730 ILCS 210 (state, 2021) and 34 U.S.C. § 60105 (federal). The current dashboard is at https://public.data.illinois.gov/#/site/Public/views/IllinoisDeathsinCustody/DeathsinCustodyDashboard.

Violent offenses. FBI Crime Data Explorer, "Crime Incident-Based Data by State", Illinois, 2020 to 2025 (`data/raw/IL-<year>.zip`, one per year, read without unzipping), downloaded from https://cde.ucr.cjis.gov/LATEST/webapp/#/pages/downloads. Each zip holds about 40 linked NIBRS tables; the script uses agencies, monthly submissions, incidents, offenses, offense types, victims, and the race and ethnicity lookups. The Illinois State Police publish the state's own NIBRS numbers at https://ilucr.nibrs.com. ICJIA's Research Hub has no NIBRS dataset; its crime data end in 2020. The RFP says ICJIA already holds NIBRS data, so we should switch to their extract if they provide one and check it against these files.

## Data consistency over the years

### Deaths in custody

Records with a date of death, by year (from the 2026-07-28 file):

| Year | Deaths | State prison | Sheriff's office | Police dept. | Agency type missing | Manner missing | Narrative given | Time of death given |
|---|---|---|---|---|---|---|---|---|
| 2016 | 118 | 91 | 19 | 6 | 2 | 17% | 4% | 20% |
| 2017 | 106 | 104 | 2 | 0 | 0 | 4% | 1% | 2% |
| 2018 | 106 | 83 | 9 | 14 | 0 | 8% | 5% | 22% |
| 2019 | 145 | 94 | 29 | 20 | 2 | 20% | 6% | 34% |
| 2020 | 223 | 168 | 31 | 23 | 1 | 7% | 11% | 22% |
| 2021 | 148 | 125 | 12 | 11 | 0 | 6% | 6% | 13% |
| 2022 | 125 | 76 | 30 | 18 | 1 | 10% | 41% | 54% |
| 2023 | 135 | 81 | 41 | 13 | 0 | 13% | 81% | 93% |
| 2024 | 132 | 99 | 21 | 11 | 1 | 12% | 89% | 96% |
| 2025 | 175 | 123 | 21 | 17 | 14 | 13% | 92% | 99% |
| 2026 | 92 | 66 | 16 | 5 | 5 | 28% | 87% | 97% |

What this means for the dashboard:

- 2026 is a partial year. Data run through 2026-06-29.
- Jail and police reporting is uneven. Sheriff's offices reported 2 deaths in 2017 and police departments none, against 19 and 6 the year before. That looks like a reporting gap, not a real drop. NPR Illinois reported in September 2026 that dozens of county jail deaths were missing from ICJIA's data.
- Reporting practice changed around 2022. Before 2022, under 12% of records have a narrative; from 2023 on, over 80% do. Time of death follows the same pattern. The Illinois Reporting of Deaths in Custody Act was enacted in 2021.
- 2020 has the most deaths (223), mostly in state prisons (168). The data cannot say why; that is for the partner team.
- Manner of death is missing for 181 dated records (12%), rising to 28% in 2026, likely because investigations are still open. The current dashboard shows these as "Missing" next to real manners of death.
- Agency type is missing for 14 records in 2025 and 5 in 2026, after being nearly complete in earlier years.
- The data dictionary does not match the data. The dictionary lists "Male/Female", "Not Hispanic, Latino" and "Accidental overdose"; the data use "M/F", "Non-Hispanic", and never use "Accidental overdose". Location has free-text "Other (...)" entries and a typo ("affecting an arrest"). `data/reference/dic_recodes.csv` maps every source value to one label.
- There is no county or location field. `data/reference/dic_facilities.csv` gives each agency name a standard facility name, town, county and town-level coordinates, which places 98% of records. The 30 without a location are records with no agency and four State Police investigation zones. Coordinates are approximate and should be replaced with street addresses before release.
- Some facilities appear under two names: "Western IL Correctional Center" and "Western Illinois Correctional Center" (49 deaths together), "Kewanee Correctional Center" and "Kewanee LSRC". The facility table merges them.
- No custody population is available, so the dashboard shows counts, not rates.

Record-level problems in the source, listed by record ID in `dashboard/qa/dic_discrepancies.csv`:

- 3 blank rows and 1 test record ("Optimum Test Agency"), both excluded. ISP's crime repository is built by Optimum Technology, which suggests the test record came from the vendor.
- 13 records with no date of death (excluded from time-based views; 12 after the test record).
- 4 incident dates after the date of death; two look like year typos (2026 for 2016, 2018 for 2017).
- 2 ages under 14, including one recorded as 0 that may mean missing.
- 20 records with no responsible agency.

Our totals match the current Tableau dashboard exactly: 1,505 deaths; 956 natural causes, 181 missing manner, 142 suicides; 1,110 state prison, 231 sheriff's office; 4.1% female.

### Reported violent offenses (NIBRS)

| Year | Agencies listed | Agencies reporting | Reporting all 12 months | Population served by full-year agencies | Reported violent offenses | Rate per 100k (full-year agencies) |
|---|---|---|---|---|---|---|
| 2020 | 9 | 9 | 1 | 1 agency only | 2,197 | not meaningful |
| 2021 | 332 | 320 | 145 | 38% | 19,951 | 327 |
| 2022 | 522 | 497 | 322 | 87% | 32,186 | 361 |
| 2023 | 627 | 591 | 438 | 96% | 36,239 | 333 |
| 2024 | 686 | 646 | 467 | 94% | 35,043 | 308 |
| 2025 | 711 | 657 | 456 | 95% | 30,863 | 266 |

Violent offenses by type (all reporting agencies):

| Year | Murder and nonnegligent manslaughter | Rape | Robbery | Aggravated assault |
|---|---|---|---|---|
| 2021 | 546 | 2,740 | 6,057 | 10,608 |
| 2022 | 881 | 4,566 | 11,259 | 15,480 |
| 2023 | 800 | 4,831 | 13,579 | 17,029 |
| 2024 | 718 | 5,565 | 11,367 | 17,393 |
| 2025 | 547 | 5,529 | 7,620 | 17,167 |

What this means for the dashboard:

- Illinois switched to NIBRS on 2021-01-01, and agencies joined over the next two years. Reported offenses rose 61% from 2021 to 2022 while the rate among full-year reporters rose 10%. Most of that rise is new agencies reporting, not more crime. The dashboard has to show coverage next to every trend.
- 2020 is not comparable. Only 9 agencies submitted NIBRS data, before the statewide switch. It should not appear as a point on a trend line.
- 2021 needs a warning. Full-year reporters served only 38% of the population. Chicago reported 7 of 12 months that year.
- ISP's own caution: results for 2016 to 2022 "should be interpreted with caution", and since 2023 ISP publishes an agency's data only after it is NIBRS-certified. A sensible default start year is 2022 or 2023; ICJIA should decide.
- Some large agencies report part of a year, for example Lake County Sheriff (8 months, 2024) and Bloomington (2 months, 2024). Their offenses count in totals but not in rates.
- Chicago accounts for about 37% of reported violent offenses in 2025.
- 1.2% of violent offenses fall outside their file's year (reported late).
- 5 agency-years appear on incidents but not in that year's agency table: Illinois State Police, Carbondale, Onarga and Melrose Park in 2021; South Beloit in 2020. The script fills their details from the agency's nearest other year.

## Forecast

`forecast.ipynb` forecasts reported violent offenses three months ahead. It uses `agency_month.csv`.

The forecast covers only the 271 agencies that submitted every month from January 2022 to December 2025, so agencies joining NIBRS can't look like a rise in offenses. They account for 87.5% of violent offenses in that period and serve about 8.5 million people. Figures from it must say they cover these agencies, not all of Illinois.

Backtest: for each month from January to October 2025, each model was fit on the data before it and forecast 1 to 3 months ahead. Average miss as a percent of the actual count:

| Series | ETS | Seasonal ARIMA | Last month's count | Same month last year | Show it? |
|---|---|---|---|---|---|
| All violent offenses | 6.6% | 8.5% | 12.2% | 18.3% | Yes |
| Aggravated assault | 5.8% | 6.3% | 14.3% | 7.4% | Yes |
| Rape | 7.9% | 6.4% | 8.3% | 9.2% | No: no clear gain over last month's count |
| Robbery | 18.0% | 22.8% | 17.8% | 53.3% | No: no better than last month's count; lags the 2025 drop |
| Murder and nonnegligent manslaughter | 26.3% | 21.4% | 28.2% | 34.1% | No: about 40 a month, too few to forecast monthly |

ETS (exponential smoothing) is used for every series. Picking the best model per series from 10 backtest months overfits: seasonal ARIMA's murder forecast for February 2026 was half the usual level because it copied one low February. For the two series worth showing, the ETS miss stays near 6 to 7% three months out, and the 80% range held the actual count in 80 to 83% of backtest months.

A series is marked reliable when ETS misses by at least 10% less than the better simple rule and its 80% range held the actual count in 70 to 90% of backtest months (`summary.csv`). With 2022 to 2025 data that is all violent offenses and aggravated assault. The dashboard's forecast tab shows every series but labels the other three as not reliable. The forecast should be re-run and re-checked each time a new year of NIBRS data arrives.

An earlier version also flagged agency-months where reporting probably broke, with a rule check and an isolation forest. It was dropped: the isolation forest found nothing the simple rule missed, and the rule check overlapped the coverage tables.

## Processing decisions

Each of these is a default that ICJIA can change.

- Violent offenses follow the FBI definition: murder and nonnegligent manslaughter (09A), rape (11A, 11B, 11C), robbery (120), and aggravated assault (13A). Other candidates, such as kidnapping and simple assault, are listed in `data/reference/nibrs_violent_offenses.csv` with `include = FALSE`.
- Counting follows FBI practice: crimes against persons count one offense per victim; robbery counts one per offense. Incidents are kept as a second measure.
- Coverage: an agency is a full-year reporter if it submitted all 12 months. Counts include every reporting agency. Rates use only full-year reporters, divided by the population those agencies serve.
- NIBRS county: taken from the agency's ORI code (IL016xxxx is county 16, Cook), which gives the home county even when the FBI lists several. Rockford is counted in Winnebago, Joliet in Will, Aurora in Kane. State agencies (State Police, Revenue, DNR and others) are labeled "Statewide agency" and kept out of county views.
- Deaths in custody categories are standardized only through `data/reference/dic_recodes.csv`. A new value in a future file stops the run until someone maps it.
- Exclusions (blank rows, test records, records with no date of death) are logged, never silent.
- Suppression applies to the deaths-in-custody breakdowns and the NIBRS victim table. NIBRS offense counts are not suppressed because the FBI and ISP already publish them by agency.

## Open questions for ICJIA

- Whether the facility view may show each death's narrative and record ID (both are in ICJIA's public file).
- Suppression rule. ICJIA already publishes the deaths file record by record, as the state law requires. With the placeholder rule, most manner-of-death cells by year and agency type are hidden, so the new dashboard would show less than the current one.
- Which NIBRS extract to use, and its counting unit (offenses, incidents, or victims).
- Violent offense list beyond the FBI definition.
- First year to show for NIBRS (2022 or 2023 suggested).
- Rule for agencies that span several counties.
- A custody population source, if rates for deaths in custody are wanted.
- Hosting for the Shiny apps.
- Whether ICJIA wants a forecast on a public dashboard at all, or only for internal planning.

## Updating the data

1. Download the new file and put it in `data/raw/`, keeping the old ones.
   - Deaths in custody: the Excel file from https://icjia.illinois.gov/researchhub/datasets/death-in-custody-reports, named `dic_<YYYY-MM-DD>.xlsx` with the download date. The newest file is used.
   - NIBRS: on https://cde.ucr.cjis.gov/LATEST/webapp/#/pages/downloads, choose "Crime Incident-Based Data by State", Illinois and the year, and save the zip as `IL-<YYYY>.zip` without unzipping it. Every year present is used.
2. Run `make all`. It rebuilds the dashboard CSVs and the forecast, then runs the tests.
3. Read the checks table (`dashboard/qa/checks.csv`, or the notebook's HTML copy in `dashboard/qa/`). If a hard check failed, nothing was written; fix the cause and run again. If a new category value appears, add it to `data/reference/dic_recodes.csv`.
4. Review the soft checks and the discrepancy log, and send record-level issues to the reporting agency.
5. The app tests compare against fixed figures, so they fail after a real data update. Check the new figures in the dashboards (`make dic`, `make vo`), have the partner team review any large changes, then update the expected numbers in `dashboard/*/tests/test_app.R` and the check figures in this README.
6. Commit the new raw file, the changed CSVs and the updated tests together.

## Writing and code rules

- Code follows ponytail (rules in `AGENTS.md`; https://github.com/DietrichGebert/ponytail): the smallest change that fully works, with a test for any new logic.
- All prose (this README, docs, dashboard text, proposal sections) follows avoid-ai-writing (https://github.com/conorbronsdon/avoid-ai-writing). Check a file with `npx --package avoid-ai-writing-detector avoid-ai-writing <file> --context technical`.
- Dashboard text uses person-first language, for example "people who died in custody".
