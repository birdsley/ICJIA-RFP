Build the two ICJIA dashboards as R Shiny apps and make this project reproducible end to end, from the raw files in `data/raw/` to running apps, with one command.

Before anything else, load and follow two skills for the whole task:
- **ponytail** (also in `AGENTS.md`): the smallest code that fully works, no speculative abstractions, few dependencies.
- **avoid-ai-writing**: for every word a person will read. That means UI labels, notes, README and docs, code comments and commit messages. We will publish this, so it has to read like a person wrote it. Check each prose file you write or change with `npx --package avoid-ai-writing-detector avoid-ai-writing <file> --context technical`.

Then read, in this order: `CLAUDE.md`, `README.md`, `docs/viz-plan.md`, `docs/requirements.md`, `dashboard/PROTOTYPES.md`, and the two prototypes in `dashboard/*/prototype/`. The prototypes are the approved design: match their views, wording, filters, click behavior and every number. Their `dash.calc` blocks are the calculations to port.

I know Python well and R less well. Keep the R plain. When you use an R idiom I may not know, explain it to me in chat with a Python comparison, not in code comments.

## What to build

1. **Deaths in custody app** (`dashboard/deaths-in-custody/app.R`). Two views, as in the prototype:
   - Overview: KPI cards; a sidebar with a two-handle year slider and multi-selects for manner of death and agency type, all selected by default, with Select all and the Unknown categories kept; the facility map, with circles sized and shaded by deaths; deaths by month, with bars for the total and a line per manner; and the facility table.
   - Facility view: opens when a facility is clicked on the map or in the table, with a back button. It has KPI cards (total, last 12 months vs the average 12 months), the same sidebar, quarterly bars of deaths, sex and race as labeled horizontal bars with count and percent (no pie charts), and one row per death including the narrative.
2. **Violent offenses app** (`dashboard/violent-offenses/app.R`). Three views, as in the prototype:
   - County overview: KPI cards; a sidebar with the year slider (2021 to 2025, default 2022 to 2025) and offense multi-select; a county map shaded by rate, with counties that have no full-year reporter hatched and labeled; offenses by month, with a strip below showing agencies reporting each month; and the county table.
   - County view: opens when a county is clicked, with a back button. It has KPI cards, quarterly bars, offenses by type, and one row per agency.
   - Forecast tab: offense picker; model cards; the chart of reported counts, the 2025 test forecasts with their 80% range (1, 2 or 3 months ahead) and the next three months with 80% and 95% ranges; the next-three-months table; the model comparison table; and the "How this forecast works" text.
3. **Shared rules for both apps:**
   - The calculations go in plain R functions in a file beside each app (for example `dashboard/<name>/R/calc.R`), separate from the UI, so they can be tested.
   - Apps read only the CSVs in `dashboard/<name>/data/` (and `forecast/`), never `data/raw/`.
   - Every chart has a tooltip and a table or text alternative.
   - Meet WCAG 2.1 AA: keyboard reachable, labeled controls, contrast, and no meaning carried by color alone.
   - Use person-first language. Show source, definitions, last-updated date and limitations on each view.
   - NIBRS figures say "reported offenses", and coverage sits next to every trend (RFP rule V3).
   - The layout works at phone width.
   - Suggested packages: shiny, bslib, leaflet (polygons and circles, no tile layer, so nothing depends on a map service), plotly, and reactable or DT. Add others only if one of these can't do the job, and tell me why.

## Reproducible end to end

- Use `renv` for every R package, including those used by the two notebooks and the tests, and commit `renv.lock`. Record the R version in the README.
- Add one entry point. A `Makefile` is fine. Targets:
  - `setup`: `renv::restore`, plus registering the R kernel if needed
  - `data`: run `notebook.ipynb`
  - `forecast`: run `forecast.ipynb`
  - `test`: all testthat files
  - `dic` and `vo`: run each app
  - `all`: data, forecast, test
  Keep it short.
- The notebooks already write every CSV the apps need; don't duplicate that logic in the apps.
- `data/raw/` stays out of git. The README says exactly where to download each raw file and what to name it.
- Prove reproducibility at the end: make a fresh clone into a temp folder, copy in only `data/raw/`, run `make setup all`, start both apps, and confirm the outputs match the committed CSVs.

## Tests that must pass

Use `testthat`. For each app, add tests of the calc functions and a `shiny::testServer` smoke test that opens each view. They must reproduce these figures, which the prototypes and pipeline already show:

- Deaths in custody (2016 to 2026, all filters on): 1,505 deaths; last 12 months +23.3% (173 vs 140.3 average); natural causes 87 in the last 12 months; median age 55. Dixon Correctional Center: 130 deaths, all male; race White 62, Black 55, Asian 1, Unknown 12; last 12 months −3.4% (12 vs 12.4).
- Violent offenses (2022 to 2025, all offenses): 134,331 reported offenses; 313.8 per 100,000 per year; 93.4% of population covered; last 12 months −13.2% (29,801 vs 34,336, 419 agencies). Cook: 72,431 offenses at 375.9. Peoria: 6,459 at 924.0.
- Forecast, all violent offenses: ETS average miss 6.6%, better simple rule 12.2%, 80% range held 83.3%, reliable. Robbery: not reliable.

If a number doesn't match, find out why before changing anything. Don't loosen a test to make it pass.

## Rules

- Follow `CLAUDE.md`. Don't change `data/raw/`. Don't change the pipeline scripts or notebooks unless a test shows a real bug; if one does, tell me first.
- Update `README.md` (layout, setup, how to run each app, how to update data), `docs/requirements.md` (move the rows this work completes) and the status list in `CLAUDE.md`.
- Ask before adding a dependency outside the suggested list, before any `git push`, and before deploying anywhere. Hosting is still an open question for ICJIA. Prepare deployment (an `rsconnect` note in the README for shinyapps.io or Posit Connect), but don't deploy.
- Work in this order and stop for me to look after each step:
  1. renv and Makefile, with `make all` passing
  2. the deaths in custody app
  3. the violent offenses app
  4. tests, docs and the fresh-clone check

  At each stop, tell me how to run what you built and what to look at.
