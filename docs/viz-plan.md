# Visualization Plan

Owner: Sam. Agents: don't invent the design. Capture Sam's idea here, mock it in Tableau, then port it to Shiny.

## Deaths in custody, tab 1: overview (Sam, 2026-11-30)

Layout, top to bottom:

1. KPI cards across the top: total deaths (follows every filter); last 12 months vs the historical 12-month average, as a percent change; most common manner of death in the last 12 months, with its count; median age at death.
2. Below the cards, three columns:
   - Left: the year slider, then a multi-select of manner of death, then a multi-select of agency type. Each list has a Select all box and starts fully selected. Unknown categories ("Not reported", "Unavailable, investigation pending", "Unknown" agency type) stay in the lists and in the figures.
   - Middle: a map of Illinois with one circle per facility at its location, shaded by deaths.
   - Right: deaths by month, as bars for all selected deaths with one line per manner of death (added 2026-11-30).
3. Full width at the bottom: a table with one row per facility: total deaths, most common manner, agency type, date of the most recent death, sorted by deaths.

The year filter is one slider with a handle at each end (start year and end year).

First pass (2026-11-30): interactive prototype at https://claude.ai/artifact/XJxAtUqneuHGYyGK9QB9ZM, built on `dashboard/deaths-in-custody/data/deaths.csv`. Choices made there that Sam has not confirmed yet:

- Circle size and shade both show deaths.
- The 12-month comparison uses the latest 12 months in the data (2025-06-30 to 2026-06-29), ignores the year slider, and follows the manner and agency type filters. The average is all deaths before that window divided by the months covered, times 12.
- "Most common manner" counts "Not reported" as a category like any other.
- The monthly lines for the five smaller manners sit between 0 and 5 and overlap. If that reads as noise, stacked bars by manner, or quarterly totals, would separate them.

## Deaths in custody, tab 2: facility detail (Sam, 2026-11-30)

Opened by clicking a facility's circle on the map or its row in the facility table; a back button returns to the overview.

1. KPI cards: total deaths at the facility (follows the filters); last 12 months vs the average 12 months, same window as the overview.
2. The same filter sidebar as tab 1, left.
3. Middle: deaths by quarter at this facility, in place of the map. One bar per quarter in one color for all deaths, no per-manner lines. Quarterly rather than monthly because a single facility has only 0 to 4 deaths in most months (Sam, 2026-11-30).
4. Right: who died there, by sex (male, female, unknown) and by race, each under a bold heading and spread to fill the panel, as labeled horizontal bars with count and percent. Bars instead of pie charts: lengths along a common baseline are easier to compare than angles, and small groups stay readable.
5. Bottom: one row per death, newest first: date, manner, where the event happened, age, sex, race, ethnicity, the report narrative (expandable) and ICJIA's record ID.

Prototype: same link as tab 1. In Shiny this becomes a second tab, or a modal, driven by the selected facility.

## Reported violent offenses (Sam, 2026-11-30)

Same structure as the deaths in custody dashboard, at the county grain: offenses can happen anywhere in a county, so the map shades whole counties instead of placing circles. Tabs at the top: Overview and Forecast. A county view opens from the map or the county table, with a back button.

### Tab 1: overview

1. KPI cards: reported violent offenses (selected years and offenses); rate per 100,000 (annual average, agencies that reported all 12 months); last 12 months vs the 12 before, counting only agencies that reported all 24 months, so new reporters can't look like a rise; share of population covered by full-year reporters.
2. Left: year range slider (2021 to 2025, default 2022 to 2025) and an offense multi-select with Select all.
3. Middle: county map shaded by rate per 100,000. Counties with no full-year reporter are grey and labeled, not shaded as low. Click a county to open it.
4. Right: reported offenses by month, bars for the total and a line per offense, with a strip below showing how many agencies reported each month (coverage next to the trend, RFP V3).
5. Bottom: one row per county: reported offenses, rate, most common offense, agencies reporting all year out of all agencies. Click a row to open the county.

### County view

1. KPI cards: reported offenses, rate per 100,000, last 12 months vs the 12 before (same rule as tab 1).
2. Same filter sidebar.
3. Middle, in place of the map: reported offenses by quarter in the county, one bar per quarter. Quarters rather than months because most counties have small monthly counts.
4. Right: offenses by type as labeled horizontal bars with count and percent (victim demographics are not available by county).
5. Bottom: one row per agency in the county: population served, months reported out of possible, reported offenses, and each offense type.

### Tab 2: forecast

1. Offense selector (one series at a time): all violent offenses and the four offense types.
2. Model cards: the ETS model in plain words, backtest error vs the best simple rule, how often the 80% range held the actual count, and the reliability verdict from `summary.csv`. Series that are not reliable say so at the top.
3. Main chart: actual monthly counts 2022 to 2025 (solid), the 2025 backtest forecasts with their 80% range (dashed, with a choice of 1, 2 or 3 months ahead), and the next three months with 80% and 95% ranges.
4. Table of the next three months, and a table comparing ETS with seasonal ARIMA and the two simple rules.
5. A plain-language explanation of how the forecast works and what it covers (the 271 agencies that reported every month, not all of Illinois).

## What every design must support (RFP)

- Volume, time trends, rates, geographic and demographic differences (where the data supports them)
- Definitions, source, last-updated date, and limitations visible on each view
- NIBRS: coverage shown alongside every trend and map
- DIC: changes in reporting practice marked on the timeline
- Accessible: summary sentence + chart + table alternative; colorblind-safe; keyboard navigable
- Person-first language throughout
- Downloadable aggregated data

## Views

| Dashboard | View | Question it answers | Chart | Filters | Mocked? | In Shiny? |
|---|---|---|---|---|---|---|
| DIC | | | | | ☐ | ☐ |
| VO | | | | | ☐ | ☐ |

## Critique of the current ICJIA dashboard (reviewed 2026-11-29)

Live: https://public.data.illinois.gov/#/site/Public/views/IllinoisDeathsinCustody/DeathsinCustodyDashboard (Tableau Server, one page).

What's on it: a total KPI (1,505), year slider (2016-2026), agency-type dropdown, treemaps of manner of death and agency type, a county-of-agency choropleth, an age histogram, and pie charts of gender and race. Click-to-filter across views.

Our scripts reproduce its numbers exactly: 1,505 total; natural causes 956, missing 181, suicide 142; state prison 1,110, sheriff's office 231; female 4.1%, unknown sex 2.8%.

Problems to fix in the redesign:
- No time trend at all, even though "time trends" is the first thing the RFP asks for. A year slider is not a trend.
- Stale and contradictory label: it says "Data through 12/31/2024" while the slider and total include 2025-2026 (data run through 2026-06-29). 2026 is partial and isn't flagged.
- Pie charts and treemaps for gender, race, manner, and agency type: hard to compare, unreadable for small slices (Asian 0.5%), and weak for accessibility. Sorted bars work better.
- Treemap labels truncated ("Death attributed to ..."), and "Missing" is shown as if it were a manner of death.
- No reporting-coverage context: no note on sheriff/jail underreporting (2 sheriff reports in 2017), the 2021 RDCA start, or narrative completeness changing after 2022.
- Color-only encoding, a map with no legend or values, no table alternative, no text summary: likely WCAG 2.1 AA failures (to confirm with axe).
- "Gender of Deceased" / "Race of Deceased" labels: use person-first labels, e.g. "People who died in custody, by sex".
- No definitions, source, or limitations panel; no download of aggregated data.
