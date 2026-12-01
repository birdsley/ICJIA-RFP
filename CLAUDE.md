# CLAUDE.md

Read `README.md` first. It has setup, the workflow, the layout, every output, the data-consistency notes, and the decisions so far. This file adds only what an agent needs on top of it.

@AGENTS.md

## Scope

We do the technical work for an ICJIA bid: data validation, the two dashboards, documentation, handoff. The partner team does criminal justice interpretation, PI, IRB and budget. If a task asks why numbers changed or what a disparity means, flag it for the partner instead of answering.

## Rules

- Code: ponytail (`AGENTS.md`; install the skill with the commands in the README). The smallest change that fully works. New logic gets a small test: `scripts/test_checks.R` or `scripts/test_modeling.R` for the pipeline, `dashboard/<name>/tests/test_app.R` for an app.
- Prose, anywhere (README, docs, dashboard text, proposal, commit messages): avoid-ai-writing (https://github.com/conorbronsdon/avoid-ai-writing; install command in the README). If the skill isn't installed, still follow it: plain words, no stock AI vocabulary, little bold, no stacked em dashes, nothing the data doesn't support. To check a file: `npx --package avoid-ai-writing-detector avoid-ai-writing <file> --context technical`.
- Final dashboards are R Shiny (RFP §3). Tableau is for mockups only, and Tableau Public publishes on save, so only aggregated CSVs from `dashboard/*/data/` go into it.
- WCAG 2.1 AA, person-first language, and definitions, source, last-updated date and limitations on every view.
- NIBRS: label figures "reported offenses", show coverage next to every trend, and never present partial reporting as total crime.
- Sam knows Python well and R less well. Keep the R plain; explain R idioms in chat with a Python comparison, not in code comments.

## Working

- Run everything: `make all` (both notebooks, then all tests; about 2 minutes). Tests only: `make test`. Apps: `make dic`, `make vo`. Packages come from `renv.lock`; after adding one, run `Rscript -e 'renv::snapshot()'`.
- Edit notebooks as JSON-aware cells, not as text files, and clear their outputs before committing (`jupyter nbconvert --clear-output --inplace notebook.ipynb forecast.ipynb`).
- App code: calculations go in `dashboard/<name>/R/calc.R` as plain functions; `app.R` holds only layout and wiring. Apps read only their own folder, never `data/raw/`.
- `data/raw/` is read-only. Lookups an analyst maintains live in `data/reference/`.
- The scripts never write files; the notebook does, and only when all hard checks pass.
- When an RFP requirement moves forward, update its row in `docs/requirements.md`. Record a new processing decision in the README's "Processing decisions" section and any new data issue in "Data consistency over the years".
- The design comes from Sam: capture it in `docs/viz-plan.md`, prototype it, then build it in Shiny under `dashboard/<name>/`. The approved prototypes are in `dashboard/<name>/prototype/`.

## Status

- [x] Both datasets run through the notebook; all hard checks pass; totals match ICJIA's current dashboard
- [x] NIBRS forecast tested in `forecast.ipynb`; results and recommendation in the README
- [x] Interactive prototypes of both dashboards approved (`dashboard/*/prototype/`, spec in `docs/viz-plan.md`)
- [x] Both dashboards built in Shiny with tests: `dashboard/deaths-in-custody/`, `dashboard/violent-offenses/`
- [x] Reproducible end to end: `renv.lock`, `Makefile`, raw data in the repository; checked from a fresh clone
- [ ] Downloadable aggregated data in the apps (RFP S13)
- [ ] Accessibility audit (axe, keyboard, screen reader) and a data dictionary per app
- [ ] Replace town-level coordinates in `data/reference/dic_facilities.csv` with street addresses
- [ ] Hosting decision with ICJIA, then deploy (README "Deploying")
- [ ] Technical sections of the proposal (due 2026-12-31)
