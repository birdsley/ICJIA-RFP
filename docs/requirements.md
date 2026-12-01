# RFP Requirements Traceability

Source: `docs/ICJIA_RFP_Justice_Counts_Dashboards.pdf`. One row per testable requirement. **Owner**: `us` = technical team, `partner` = subject-matter/PI team.
Status: ☐ not started · ◐ in progress · ☑ done (link the evidence).

## Dates

| Date | Milestone |
|---|---|
| 2026-12-31 | Proposal due (Tracy.Hahn@Illinois.gov) |
| 2027-01-15 | Award notification |
| 2027-03-01 | Work begins |
| 2027-06-15 | Draft deliverables to ICJIA |
| 2027-06-16 to 07-14 | ICJIA review |
| 2027-07-15 | Revisions returned to vendor |
| 2027-07-16 to 08-15 | Revisions + handoff |
| 2027-08-16 | Final deliverables accepted |

## Proposal contents (due 2026-12-31)

| # | Requirement | Owner | Status | Where |
|---|---|---|---|---|
| P1 | Understanding of tasks and deliverables | us + partner | ☐ | proposal draft |
| P2 | Data acquisition plan | us | ☐ | proposal draft, README "Data sources" |
| P3 | Detailed dashboard design | us | ◐ | `docs/viz-plan.md`, prototypes, Shiny apps in `dashboard/` |
| P4 | Detailed handoff plan | us | ☐ | proposal draft |
| P5 | Plan for review and advisory support | partner | ☐ | |
| P6 | Examples of prior dashboards | us + partner | ◐ | The two Shiny apps double as samples |
| P7 | Personnel and qualifications (PI must hold a PhD) | partner | ☐ | |
| P8 | Work plan with milestones and review periods | us + partner | ☐ | |
| P9 | Approach to data quality, accessibility, privacy, docs, staff orientation | us | ☐ | proposal draft |
| P10 | Line-item budget at state rates, including recurring costs | partner (we supply tech costs) | ☐ | |
| P11 | Disclose proprietary components and service dependencies | us | ◐ | README "What you need": all open source, no paid services |

## Scope of work: both dashboards

| # | Requirement (RFP §) | Owner | Status | Where |
|---|---|---|---|---|
| S1 | Feasibility check: does the data support the measures, geography, demographics, and trends? (§1) | us | ☐ | README "Data sources" |
| S2 | Identify data quality gaps, privacy risks, limitations (§1) | us | ☐ | `dashboard/qa/` |
| S3 | Scripts automate data prep; manual steps documented (§2) | us | ☑ | `make all` runs both notebooks and the tests from `data/raw/` |
| S4 | Verify dashboard measures match the source data (§2) | us | ◐ | reconcile checks in `scripts/`; app tests in `dashboard/*/tests/` check every headline figure |
| S5 | Document variables, calculations, sources, coverage, limits (§2) | us | ◐ | README "Outputs" and "Processing decisions"; definitions in each app footer. A data dictionary per app is still to do |
| S6 | Handle changes in definitions and reporting over time (§2) | us | ☐ | |
| S7 | Validation procedure ICJIA staff can rerun (§2) | us | ◐ | README "Updating the data"; `make all` and `dashboard/qa/checks.csv` |
| S8 | Built in **R Shiny**; design template co-developed with ICJIA (§3) | us | ◐ | `dashboard/deaths-in-custody/app.R`, `dashboard/violent-offenses/app.R`; design template still to agree with ICJIA |
| S9 | Clear navigation, readable charts, consistent design (§3) | us | ◐ | Both apps share one layout, palette and type; needs ICJIA usability review |
| S10 | Explore trends and geographic/demographic differences (§3) | us | ◐ | Maps, monthly and quarterly trends, facility and county views; DIC sex and race by facility |
| S11 | Definitions, sources, update dates, limitations on every view (§3) | us | ☑ | Footer with source, run date, data-through date, definitions and limitations on every view of both apps |
| S12 | Distinguish coverage changes from measure changes (§3) | us | ☑ | VO: agencies-reporting strip under every trend, coverage KPI, hatched counties, fixed agency panel for the forecast |
| S13 | Downloadable data, privacy-safe (§3) | us | ☐ | |
| S14 | Person-first, non-stigmatizing language (§3) | us | ◐ | App text uses person-first language; partner team to review |
| S15 | WCAG 2.1 AA + IITAA (§3, Additional) | us | ◐ | Labeled controls, keyboard path through tables, colorblind-checked palette, table view of every chart; no axe or IITAA audit yet |
| S16 | ICJIA suppression/aggregation rules applied (§3) | us | ◐ | `scripts/checks.R` |
| S17 | Prototypes for ICJIA review before final build (§3) | us | ◐ | Claude prototypes and the Shiny apps are ready for ICJIA review |
| S18 | Test accuracy, function, usability, accessibility, reliability (§4) | us | ◐ | `make test`: `scripts/test_checks.R`, `scripts/test_modeling.R`, `dashboard/*/tests/test_app.R`; `dashboard/qa/checks.csv` |
| S19 | Deploy, or support deployment, in ICJIA environment (§4) | us | ◐ | README "Deploying" (rsconnect); hosting not decided, nothing deployed |
| S20 | Handoff: train staff, recorded orientation optional (§5) | us | ☐ | |

## Dashboard-specific

| # | Requirement | Owner | Status |
|---|---|---|---|
| D1 | DIC: review existing dashboard, data, and prep procedures | us | ☐ |
| D2 | DIC: validate existing measures and calculations; log discrepancies | us | ◐ |
| D3 | DIC: reconcile issues with ICJIA staff | us + ICJIA | ☐ |
| D4 | DIC: show changes in reporting practice over time | us | ◐ |
| V1 | VO: ICJIA-approved offense categories, measures, filters, periods | us + ICJIA | ☐ |
| V2 | VO: agency participation and completeness shown | us | ☑ |
| V3 | VO: never present incomplete reporting as comprehensive crime | us | ☑ |

## Handoff package (per dashboard, §4)

| # | Item | Status |
|---|---|---|
| H1 | Complete source code and pipeline scripts | ☑ |
| H2 | Data dictionary, calculation docs, validation procedures | ☐ |
| H3 | Install, deploy, update, maintain, troubleshoot instructions | ◐ |
| H4 | Software, dependencies, licenses, recurring costs | ◐ |
| H5 | Test results and an issue log (resolved and outstanding) | ◐ |
| H6 | PDF deliverables pass Acrobat Accessibility + PAC (PDF/UA, WCAG 2.1 AA) | ☐ |

## Ongoing

- Monthly status calls and monthly progress reports (partner leads; we supply technical status).
