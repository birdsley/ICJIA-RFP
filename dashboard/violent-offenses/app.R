# Reported violent offenses dashboard. Design: prototype/ and docs/viz-plan.md.
# Shiny loads R/calc.R before this file runs.

library(shiny)
library(bslib)
library(leaflet)
library(plotly)
library(reactable)

am <- read_agency_month()
cov <- readr::read_csv("data/coverage_by_county.csv", show_col_types = FALSE)
notes <- with(readr::read_csv("data/data_notes.csv", show_col_types = FALSE), setNames(value, key))
fc_notes <- with(readr::read_csv("forecast/forecast_notes.csv", show_col_types = FALSE), setNames(value, key))
fc_series <- readr::read_csv("forecast/series.csv", show_col_types = FALSE, col_types = readr::cols(month = "c"))
fc_backtest <- readr::read_csv("forecast/backtest.csv", show_col_types = FALSE, col_types = readr::cols(month = "c", origin = "c"))
fc_forecast <- readr::read_csv("forecast/forecast.csv", show_col_types = FALSE, col_types = readr::cols(month = "c"))
fc_summary <- readr::read_csv("forecast/summary.csv", show_col_types = FALSE)
fc_accuracy <- readr::read_csv("forecast/accuracy.csv", show_col_types = FALSE)
geo <- jsonlite::read_json("illinois_counties.geojson")

years <- range(am$year)
default_years <- c(max(years[1], 2022), years[2])
SERIES <- c("All violent offenses", OFFENSES)
short <- function(o) ifelse(o == "Murder and nonnegligent manslaughter", "Murder", o)

# Colors from the dataviz reference palette, checked with its colorblind validator.
# Single-series bars use slot 1; the four offense types use other slots so they never share it.
blue <- "#2a78d6"
bar_grey <- "#cfd3d8"
ink <- "#1a1a1a"
offense_colors <- setNames(c("#eb6834", "#1baf7a", "#4a3aa7", "#e87ba4"), OFFENSES)
map_ramp <- c("#86b6ef", "#5598e7", "#2a78d6", "#1c5cab", "#0d366b")

fmt <- function(x) format(round(x), big.mark = ",", trim = TRUE)
fmt1 <- function(x) if (is.na(x)) "n/a" else format(x, big.mark = ",", nsmall = 1, trim = TRUE)
pct <- function(x) if (is.na(x)) "n/a" else sprintf("%.1f%%", x)
signed <- function(v) if (is.na(v)) "n/a" else sprintf("%+.1f%%", v)
change_class <- function(v) if (is.na(v) || v == 0) "" else if (v > 0) "up" else "down"
month_label <- function(m) format(as.Date(paste0(m, "-01")), "%b %Y")
as_month_date <- function(m) as.Date(paste0(m, "-01"))

# Label position for a county: the mean of the points on its largest ring.
centroid <- function(f) {
  rings <- if (f$geometry$type == "Polygon") list(f$geometry$coordinates[[1]]) else lapply(f$geometry$coordinates, `[[`, 1)
  xy <- matrix(unlist(rings[[which.max(lengths(rings))]]), ncol = 2, byrow = TRUE)
  colMeans(xy)
}
county_names <- vapply(geo$features, function(f) f$properties$name, "")
county_xy <- t(vapply(geo$features, centroid, numeric(2)))
all_xy <- matrix(unlist(lapply(geo$features, function(f) f$geometry$coordinates)), ncol = 2, byrow = TRUE)
bbox <- c(range(all_xy[, 1]), range(all_xy[, 2]))

pick_list <- function(id, label, choices, names = choices) {
  tags$fieldset(
    tags$legend(label),
    div(class = "select-all", checkboxInput(paste0(id, "_all"), "Select all", TRUE)),
    checkboxGroupInput(id, NULL, choiceNames = names, choiceValues = choices, selected = choices)
  )
}
kpi <- function(title, id, ...) {
  div(class = "vo-card", h3(title), div(class = "vo-big", uiOutput(id, inline = TRUE)), div(class = "vo-sub", ...))
}
panel <- function(title, ...) div(class = "vo-panel", h2(title), ...)
note <- function(...) p(class = "vo-note", ...)
table_toggle <- function(id) tags$details(class = "vo-note", tags$summary("Show the numbers as a table"), reactableOutput(id))
legend_item <- function(label, color, cls = NULL) tags$li(tags$i(class = cls, style = paste0("background:", color)), label)

# Labeled HTML bars: count and percent are text, so color carries no meaning on its own.
mix_bars <- function(df) {
  lapply(seq_len(nrow(df)), function(i) {
    div(class = "demo-row",
        span(df$offense[i]),
        span(class = "val", strong(fmt(df$offenses[i])), sprintf(" · %.1f%%", df$share[i])),
        div(class = "trk", div(class = "bar", style = sprintf("width:%s%%;background:%s", df$share[i], offense_colors[[df$offense[i]]]))))
  })
}

# Same layout and type as the deaths in custody app.
css <- "
body { background: #f4f5f7; color: #1a1a1a; }
.vo { display: grid; gap: 24px; padding: 8px 16px 24px; max-width: 1600px; margin: 0 auto; }
.vo h1 { font-family: Georgia, 'Times New Roman', serif; font-weight: 400; font-size: 2rem; margin: 0; line-height: 1.1; }
.vo-lede { margin: 6px 0 0; color: #55595f; max-width: 80ch; }
.vo-lede strong { color: #1a1a1a; font-weight: 600; }
.vo-kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(190px, 1fr)); gap: 16px; }
.vo-card, .vo-panel { background: #fff; border: 1px solid #e3e5e8; border-radius: 8px; min-width: 0; }
.vo-card { padding: 20px; display: grid; gap: 4px; align-content: start; }
.vo-card h3 { margin: 0; font-size: .85rem; font-weight: 500; color: #55595f; }
.vo-big { font-family: Georgia, 'Times New Roman', serif; font-size: 2rem; line-height: 1.1; font-variant-numeric: tabular-nums; overflow-wrap: anywhere; }
.vo-sub { font-size: .85rem; color: #55595f; }
.up { color: #b3261e; } .down { color: #1e6b34; }
.vo-main { display: grid; gap: 16px; grid-template-columns: minmax(0, 1fr); }
@media (min-width: 760px) { .vo-main { grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); } .vo-filters { grid-column: 1 / -1; } }
@media (min-width: 1180px) {
  .vo-main { grid-template-columns: 230px minmax(0, 1fr) minmax(0, 1.25fr); } .vo-filters { grid-column: auto; }
  .vo-main.county { grid-template-columns: 230px minmax(0, 1.5fr) minmax(0, 1fr); }
  .vo-main.fc { grid-template-columns: 230px minmax(0, 1fr); }
}
.vo-panel { padding: 16px; }
.vo-panel h2 { margin: 0 0 8px; font-size: 1rem; font-weight: 600; }
.vo-filters { display: grid; gap: 16px; align-content: start; }
@media (min-width: 760px) and (max-width: 1179px) { .vo-filters { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
.vo-filters fieldset, .vo-filters > div { min-width: 0; }
.vo-filters .shiny-input-container { width: 100%; }
.vo-filters fieldset legend, .vo-filters .control-label { font-size: .85rem; font-weight: 500; color: #55595f; margin-bottom: 4px; }
.vo-filters .form-group { margin-bottom: 0; }
/* Every checkbox and radio label in the filters uses the same font, size and weight. */
.vo-filters .checkbox, .vo-filters .checkbox label, .vo-filters .radio, .vo-filters .radio label { font: inherit; font-size: .9rem; font-weight: 400; margin: 0; }
.select-all { border-bottom: 1px solid #e3e5e8; padding-bottom: 4px; margin-bottom: 6px; }
.vo-years { display: flex; flex-direction: column; }
.vo-years .shiny-input-container { display: contents; }
.vo-years .control-label { order: 1; }
.vo-yearval { order: 2; font-weight: 600; }
.vo-years .irs { order: 3; }
.vo-ends { order: 4; display: flex; justify-content: space-between; font-size: .85rem; color: #55595f; }
.irs--shiny .irs-from, .irs--shiny .irs-to, .irs--shiny .irs-single, .irs--shiny .irs-grid, .irs--shiny .irs-min, .irs--shiny .irs-max { display: none; }
.irs--shiny .irs-line { background: #e3e5e8; border: 0; height: 4px; top: 25px; }
.irs--shiny .irs-bar { background: #1a1a1a; border: 0; height: 4px; top: 25px; }
.irs--shiny .irs-handle { background: #1a1a1a; border: 3px solid #fff; box-shadow: 0 0 0 1px #1a1a1a; width: 20px; height: 20px; top: 17px; }
.vo-note { font-size: .85rem; color: #55595f; margin: 8px 0 0; }
.leaflet-container { background: #fff; }
.county-label { background: none; border: 0; box-shadow: none; font-size: 11px; color: #1a1a1a; text-shadow: 0 0 2px #fff, 0 0 2px #fff; }
.vo-legend { display: flex; flex-wrap: wrap; gap: 4px 14px; margin: 0 0 8px; padding: 0; list-style: none; font-size: .85rem; }
.vo-legend li { display: flex; align-items: center; gap: 6px; }
.vo-legend i { display: inline-block; width: 14px; height: 3px; border-radius: 2px; }
.vo-legend i.sq { width: 12px; height: 12px; }
.vo-legend i.dash { background: repeating-linear-gradient(90deg, #2a78d6 0 4px, transparent 4px 7px) !important; }
.hatch { background: repeating-linear-gradient(45deg, #8b939c 0 1.5px, #fff 1.5px 5px) !important; border: 1px solid #d5d8dc; }
.demo-row { display: grid; grid-template-columns: minmax(0, 1fr) auto; gap: 2px 10px; margin-bottom: 14px; font-size: .9rem; }
.demo-row .val { color: #55595f; white-space: nowrap; }
.demo-row .val strong { color: #1a1a1a; font-weight: 500; }
.demo-row .trk { grid-column: 1 / -1; height: 14px; background: #eceef1; border-radius: 3px; }
.demo-row .bar { height: 100%; border-radius: 3px; }
.link { background: none; border: 0; padding: 0; text-align: left; text-decoration: underline; text-decoration-color: #c4c8ce; text-underline-offset: 3px; color: inherit; }
.vo-back { justify-self: start; }
.vo-tag { margin-left: 6px; font-size: .75rem; color: #55595f; white-space: nowrap; }
.vo-alert { border: 1px solid #e3b4a6; background: #fdf3f0; border-radius: 8px; padding: 12px 16px; }
.vo-badge { display: inline-block; font-weight: 600; font-size: 1.1rem; }
.vo-badge.ok { color: #1e6b34; } .vo-badge.warn { color: #b3261e; }
.vo-pair { display: grid; gap: 16px; grid-template-columns: repeat(auto-fit, minmax(320px, 1fr)); }
.vo-explain h3 { font-size: .95rem; font-weight: 600; margin: 16px 0 4px; }
.vo-explain p, .vo-explain li { max-width: 75ch; }
.vo-foot { font-size: .85rem; color: #55595f; }
.nav-underline { margin-bottom: 8px; }
"

# On a view change: set the column widths for that view, and move focus (and scroll) to the back button.
view_js <- "$(document).on('shiny:value', function(e) {
  if (e.name !== 'view') return;
  $('#main-grid').toggleClass('county', e.value === 'county');
  if (e.value === 'county') setTimeout(function() { document.getElementById('back').focus(); }, 50);
});"

# Hatch pattern for counties with no full-year reporter, and a hover tooltip on each county.
map_js <- "function(el, x) {
  var map = this;
  setTimeout(function() {
    var svg = el.querySelector('.leaflet-overlay-pane svg');
    if (svg && !svg.querySelector('#vo-hatch')) svg.insertAdjacentHTML('afterbegin',
      '<defs><pattern id=\"vo-hatch\" patternUnits=\"userSpaceOnUse\" width=\"6\" height=\"6\" patternTransform=\"rotate(45)\">' +
      '<rect width=\"6\" height=\"6\" fill=\"#fff\"/><line x1=\"0\" y1=\"0\" x2=\"0\" y2=\"6\" stroke=\"#8b939c\" stroke-width=\"1.5\"/></pattern></defs>');
    map.eachLayer(function(l) { if (l.feature && l.feature.properties.tip) l.bindTooltip(l.feature.properties.tip, {sticky: true}); });
  }, 0);
}"

on_view <- function(view, ...) conditionalPanel(sprintf("output.view == '%s'", view), ...)

filters <- div(
  class = "vo-panel vo-filters",
  div(class = "vo-years",
      sliderInput("years", "Years", min = years[1], max = years[2], value = default_years, step = 1, sep = ""),
      div(class = "vo-yearval", textOutput("years_label", inline = TRUE)),
      div(class = "vo-ends", span(years[1]), span(years[2]))),
  pick_list("offense", "Offense", OFFENSES)
)

overview_head <- tagList(
  tags$header(h1("Reported violent offenses in Illinois"), uiOutput("lede")),
  div(class = "vo-kpis",
      kpi("Reported violent offenses, selected years", "k_total", "All reporting agencies; changes with every filter"),
      kpi("Rate per 100,000 residents, per year", "k_rate", "Agencies that reported all 12 months"),
      kpi("Last 12 months vs the 12 before", "k_change", textOutput("k_change_sub", inline = TRUE)),
      kpi("Population covered by full-year reporters", "k_cov", "Share of the population that NIBRS agencies serve, selected years"))
)

county_head <- tagList(
  tags$header(style = "display: grid; gap: 8px;",
              actionButton("back", "← All counties", class = "btn-outline-secondary btn-sm vo-back"),
              h1(textOutput("c_name", inline = TRUE)),
              p(class = "vo-lede", "Violent offenses reported by the agencies in this county. Figures follow the filters on the left.")),
  div(class = "vo-kpis",
      kpi("Reported violent offenses, selected years", "c_total", textOutput("c_total_sub", inline = TRUE)),
      kpi("Rate per 100,000 residents, per year", "c_rate", "Agencies that reported all 12 months"),
      kpi("Last 12 months vs the 12 before", "c_change", textOutput("c_change_sub", inline = TRUE)))
)

county_tab <- div(
  class = "vo",
  on_view("overview", overview_head),
  on_view("county", county_head),
  div(
    id = "main-grid", class = "vo-main",
    filters,
    on_view("overview",
            panel("Rate by county",
                  leafletOutput("map", height = 520),
                  uiOutput("map_legend"),
                  note("Reported offenses per 100,000 residents per year, from agencies that reported all 12 months. Hatched counties had no agency that did. Click a county to open it, or use the county table below."))),
    on_view("overview",
            panel("Reported offenses by month",
                  uiOutput("trend_legend"),
                  plotlyOutput("trend", height = 480),
                  note("Bars: all selected offenses each month; lines: each offense. The strip below counts the agencies that reported each month. Part of any rise in 2021 and 2022 is agencies joining NIBRS."),
                  table_toggle("trend_table"))),
    on_view("county",
            panel("Reported offenses by quarter",
                  plotlyOutput("quarterly", height = 480),
                  note("Each bar is all selected offenses in one quarter. The strip counts the county's agencies that reported each month."),
                  table_toggle("quarterly_table"))),
    on_view("county",
            panel("Offenses by type",
                  uiOutput("mix"),
                  note("Share of reported offenses in this county, selected years. Victim demographics are not available by county.")))
  ),
  on_view("overview",
          panel("Reported offenses by county",
                note("Select a county to see its agencies and trend."),
                reactableOutput("counties"))),
  on_view("county",
          panel("Agencies in this county",
                reactableOutput("agencies"),
                note("Population is the latest selected year's, as the FBI lists it. \"Months reported\" is out of the months in the selected years. Offense columns ignore the offense filter.")))
)

forecast_tab <- div(
  class = "vo",
  tags$header(
    h1("Three-month forecast"),
    p(class = "vo-lede", "Reported violent offenses for the next three months, for the ", strong(fmt(as.numeric(fc_notes[["panel_agencies"]]))),
      " agencies that reported every month from 2022 to 2025. They account for ", strong(paste0(fc_notes[["panel_share_pct"]], "%")),
      " of reported violent offenses in those years and serve ", strong(fmt(as.numeric(fc_notes[["panel_population"]]))),
      " people. It is not a forecast for all of Illinois.")),
  uiOutput("fc_alert"),
  div(
    class = "vo-main fc",
    div(class = "vo-panel vo-filters",
        radioButtons("fc_offense", "Offense", choiceValues = SERIES, selected = SERIES[1],
                     choiceNames = lapply(SERIES, function(o) {
                       ok <- fc_summary$reliable[fc_summary$offense == o]
                       span(o, span(class = "vo-tag", if (isTRUE(ok)) "Reliable" else "Not reliable"))
                     })),
        radioButtons("fc_h", "Past forecasts shown, made", c("1 month ahead" = 1, "2 months ahead" = 2, "3 months ahead" = 3))),
    div(style = "display: grid; gap: 16px; min-width: 0;",
        div(class = "vo-kpis",
            div(class = "vo-card", h3("Reliable enough to use?"), uiOutput("fc_verdict"),
                div(class = "vo-sub", "Must beat the better simple rule by 10% and keep its 80% range honest")),
            kpi("Average miss in the 2025 test", "fc_mape", textOutput("fc_mape_sub", inline = TRUE)),
            kpi("80% range held the actual count", "fc_cov", "of 2025 test forecasts (near 80% is honest)"),
            kpi("Model", "fc_form", textOutput("fc_form_sub", inline = TRUE))),
        div(class = "vo-panel",
            h2(textOutput("fc_title", inline = TRUE)),
            tags$ul(class = "vo-legend",
                    legend_item("Reported", ink),
                    legend_item("Forecast", blue, "dash"),
                    legend_item("80% range", "rgba(42, 120, 214, 0.30)", "sq"),
                    legend_item("95% range", "rgba(42, 120, 214, 0.14)", "sq")),
            plotlyOutput("fc_chart", height = 420),
            note("Solid line: reported offenses. In 2025, the dashed line is what the model forecast before each month happened, with its 80% range. After the last month of data, it is the forecast, with 80% and 95% ranges. Hover for numbers.")),
        div(class = "vo-pair",
            panel("Next three months", reactableOutput("fc_next")),
            panel("How the models compared in the 2025 test",
                  reactableOutput("fc_models"),
                  note("Average miss: the gap between forecast and actual as a share of the actual, averaged over 1 to 3 months ahead. Bias: positive means forecasts ran high. The two naive rows are the simple rules a model has to beat."))),
        div(class = "vo-panel vo-explain",
            h2("How this forecast works"),
            h3("What it covers"),
            p("Only agencies that sent NIBRS data for every month from January 2022 to December 2025. Agencies joined NIBRS throughout this period, so counting every agency would make the joining look like a rise in offenses. Holding the same agencies fixed means the series measures reported offenses, not reporting."),
            h3("The model"),
            p("Exponential smoothing (ETS) builds each forecast from three parts it learns from the history: the current level, any trend, and the usual pattern across the year (for example, more aggravated assaults in summer). Recent months count more than older ones. The software tries the combinations and keeps the one that fits best; the Model card says which it kept for this offense."),
            h3("How it was tested"),
            p("For each month from January to October 2025, the model was fit only on the months before it and asked for the next one, two and three months. Those forecasts were then compared with what agencies actually reported. The same was done for seasonal ARIMA, a second standard model, and for two simple rules: \"same as last month\" and \"same as this month last year\". A forecast that cannot beat the simple rules adds nothing."),
            h3("The ranges"),
            p("The 80% range should hold the actual count in about 8 of 10 months, the 95% range in about 19 of 20. The test checks this for the 80% range. A range that holds far more often is too wide to be useful; one that holds far less often is overconfident."),
            h3("Limits"),
            tags$ul(
              tags$li("Four years of monthly data is a short history, so the model cannot learn rare events or sudden changes in policy or reporting."),
              tags$li("Monthly murder counts are small, so their forecast is too uncertain to rely on."),
              tags$li("The forecast is refit and retested each time a new year of NIBRS data arrives."))))
  )
)

about <- tags$footer(
  class = "vo vo-foot",
  p(sprintf("Source: FBI Crime Data Explorer, National Incident-Based Reporting System (NIBRS) files for Illinois, %s to %s, processed by this project's notebook on %s.",
            years[1], years[2], notes[["pipeline_run"]])),
  tags$details(
    tags$summary("Definitions and limitations"),
    tags$ul(
      tags$li("These are offenses reported by agencies that send NIBRS data, not all crime. Agencies joined NIBRS from 2021 on, so coverage is shown next to every trend."),
      tags$li("Violent offenses follow the FBI definition: murder and nonnegligent manslaughter, rape, robbery and aggravated assault. Murder, rape and aggravated assault count one offense per victim; robbery counts one per offense. An offense is counted in the month it happened."),
      tags$li("Rates use only agencies that reported all 12 months of a year, divided by the population those agencies serve."),
      tags$li("Counties come from each agency's ORI code. State agencies such as the Illinois State Police are in statewide totals but not on the map or in the county table."),
      tags$li("2021 needs care: agencies that reported all year served only 38% of the population. 2020 is left out: only 9 agencies sent NIBRS data, before the statewide switch.")
    )
  )
)

ui <- page_fluid(
  title = "Reported violent offenses in Illinois",
  theme = bs_theme(version = 5, preset = "bootstrap"),
  lang = "en",
  tags$head(tags$style(css), tags$script(view_js)),
  div(style = "display: none;", textOutput("view")),
  div(style = "max-width: 1600px; margin: 0 auto; padding: 16px 16px 0;",
      navset_underline(id = "tab",
                       nav_panel("Offenses by county", county_tab),
                       nav_panel("Three-month forecast", forecast_tab))),
  about
)

server <- function(input, output, session) {
  # Keep the Select all box in step with its list, without the two updates undoing each other.
  observeEvent(input$offense_all, {
    full <- length(input$offense) == length(OFFENSES)
    if (input$offense_all && !full) updateCheckboxGroupInput(session, "offense", selected = OFFENSES)
    if (!input$offense_all && full) updateCheckboxGroupInput(session, "offense", selected = character(0))
  }, ignoreInit = TRUE)
  observeEvent(input$offense, updateCheckboxInput(session, "offense_all", value = length(input$offense) == length(OFFENSES)),
               ignoreNULL = FALSE, ignoreInit = TRUE)

  offs <- reactive(intersect(OFFENSES, input$offense))
  county <- reactiveVal(NULL)
  output$view <- renderText(if (is.null(county())) "overview" else "county")
  outputOptions(output, "view", suspendWhenHidden = FALSE)
  observeEvent(input$pick, county(input$pick))
  observeEvent(input$map_geojson_click, county(input$map_geojson_click$properties$name))
  observeEvent(input$back, county(NULL))

  k <- reactive(vo_kpis(am, cov, input$years, offs()))
  ct <- reactive(county_table(am, cov, input$years, offs()))
  monthly <- reactive(monthly_counts(am, input$years, offs(), county()))
  output$years_label <- renderText(if (input$years[1] == input$years[2]) input$years[1] else paste(input$years[1], "to", input$years[2]))

  # Overview
  output$lede <- renderUI(p(class = "vo-lede", "Agencies reported ", strong(fmt(k()$total)),
                            " violent offenses in the selected years. Agencies that reported all 12 months served ", strong(pct(k()$coverage_pct)),
                            " of the population covered by NIBRS agencies, so these are reported offenses, not all crime."))
  output$k_total <- renderUI(fmt(k()$total))
  output$k_rate <- renderUI(fmt1(k()$rate))
  output$k_change <- renderUI(span(class = change_class(k()$change_pct), signed(k()$change_pct)))
  output$k_change_sub <- renderText(sprintf("%s vs %s, counting only the %s agencies that reported all 24 months; %s to %s",
                                            fmt(k()$last12), fmt(k()$prev12), fmt(k()$agencies24), month_label(k()$window_start), month_label(k()$window_end)))
  output$k_cov <- renderUI(pct(k()$coverage_pct))

  # Counties shaded in five classes with equal numbers of counties; no full-year reporter is hatched and labeled.
  rate_breaks <- reactive({
    r <- ct()$rate[!is.na(ct()$rate)]
    if (length(r)) quantile(r, seq(0, 1, 0.2), names = FALSE) else NULL
  })
  output$map <- renderLeaflet({
    tbl <- ct()
    q <- rate_breaks()
    features <- lapply(geo$features, function(f) {
      r <- tbl[tbl$county == f$properties$name, ]
      has_rate <- nrow(r) == 1 && !is.na(r$rate) && !is.null(q)
      fill <- if (has_rate) map_ramp[findInterval(r$rate, q[2:5]) + 1] else "url(#vo-hatch)"
      f$properties$style <- list(fillColor = fill, fillOpacity = 1, color = "#fff", weight = 0.8, opacity = 1)
      f$properties$tip <- paste0("<strong>", f$properties$name, " County</strong><br>",
                                 if (nrow(r)) paste0(fmt(r$offenses), " reported offenses<br>",
                                                     if (is.na(r$rate)) "No agency reported all 12 months" else paste(fmt1(r$rate), "per 100,000 per year"),
                                                     "<br>Population covered: ", pct(r$coverage_pct))
                                 else "No NIBRS reports in these years",
                                 "<br>Click for this county")
      f
    })
    unrated <- !county_names %in% tbl$county[!is.na(tbl$rate)]
    leaflet(options = leafletOptions(attributionControl = FALSE, zoomControl = FALSE, scrollWheelZoom = FALSE, zoomSnap = 0.1)) |>
      fitBounds(bbox[1], bbox[3], bbox[2], bbox[4]) |>
      addGeoJSON(list(type = "FeatureCollection", features = features)) |>
      addLabelOnlyMarkers(lng = county_xy[unrated, 1], lat = county_xy[unrated, 2], label = county_names[unrated],
                          labelOptions = labelOptions(noHide = TRUE, textOnly = TRUE, direction = "center", className = "county-label")) |>
      htmlwidgets::onRender(map_js)
  })
  output$map_legend <- renderUI({
    q <- rate_breaks()
    items <- if (is.null(q)) list() else lapply(1:5, function(i) legend_item(sprintf("%s–%s", fmt(q[i]), fmt(q[i + 1])), map_ramp[i], "sq"))
    tags$ul(class = "vo-legend", style = "margin-top: 8px;", items, legend_item("No full-year reporter", "#fff", "sq hatch"))
  })

  output$trend_legend <- renderUI(tags$ul(class = "vo-legend",
                                          legend_item("All selected offenses", bar_grey, "sq"),
                                          lapply(offs(), function(o) legend_item(short(o), offense_colors[[o]]))))

  # Bars (and optional lines) over a strip of agencies reporting each month, sharing the time axis.
  with_strip <- function(top, strip) {
    subplot(top, strip, nrows = 2, heights = c(0.82, 0.18), shareX = TRUE, titleY = TRUE) |>
      layout(hovermode = "x unified", showlegend = FALSE, bargap = 0.15, font = list(color = ink),
             margin = list(l = 56, r = 8, t = 8, b = 30),
             xaxis = list(title = "", showgrid = FALSE),
             yaxis = list(title = "", gridcolor = "#eceef1", tickformat = ","),
             yaxis2 = list(title = list(text = "Agencies<br>reporting", font = list(size = 11)), gridcolor = "#eceef1", nticks = 2)) |>
      config(displayModeBar = FALSE)
  }
  strip_plot <- function(total) {
    plot_ly(total, x = ~as_month_date(month), y = ~agencies, type = "bar", marker = list(color = "#8b939c"),
            name = "Agencies reporting", hovertemplate = "%{y} agencies reporting<extra></extra>")
  }

  output$trend <- renderPlotly({
    t <- monthly()$total
    p <- plot_ly(t, x = ~as_month_date(month), y = ~offenses, type = "bar", marker = list(color = bar_grey),
                 name = "All selected offenses", hovertemplate = "%{y:,} reported<extra>All selected</extra>")
    for (o in offs()) {
      b <- monthly()$by_offense[monthly()$by_offense$offense == o, ]
      p <- add_lines(p, data = b, x = ~as_month_date(month), y = ~offenses, name = short(o), inherit = FALSE,
                     line = list(width = 2, color = offense_colors[[o]]), hovertemplate = paste0("%{y:,}<extra>", short(o), "</extra>"))
    }
    with_strip(layout(p, xaxis = list(hoverformat = "%B %Y")), strip_plot(t))
  })
  output$trend_table <- renderReactable({
    t <- monthly()$total
    wide <- if (length(offs())) tidyr::pivot_wider(monthly()$by_offense, names_from = offense, values_from = offenses) else data.frame(month = t$month)
    reactable(merge(t, wide, by = "month") |> dplyr::rename(Month = month, `All selected offenses` = offenses, `Agencies reporting` = agencies),
              pagination = FALSE, height = 360, compact = TRUE)
  })

  output$counties <- renderReactable({
    tbl <- ct()
    tbl$reporting <- paste(tbl$full_agencies, "of", tbl$agencies)
    reactable(
      tbl[, c("county", "offenses", "rate", "top_offense", "reporting", "coverage_pct")],
      pagination = FALSE, height = 480, compact = TRUE,
      columns = list(
        county = colDef("County", minWidth = 140, cell = function(value) {
          tags$button(type = "button", class = "link", value,
                      onclick = sprintf("Shiny.setInputValue('pick', %s, {priority: 'event'});", jsonlite::toJSON(value, auto_unbox = TRUE)))
        }),
        offenses = colDef("Reported offenses", format = colFormat(separators = TRUE)),
        rate = colDef("Rate per 100,000", na = "n/a", format = colFormat(digits = 1, separators = TRUE)),
        top_offense = colDef("Most common offense", minWidth = 160, cell = function(value) short(value)),
        reporting = colDef("Agencies reporting all year, last selected year", minWidth = 170, align = "right"),
        coverage_pct = colDef("Population covered", na = "n/a", format = colFormat(suffix = "%", digits = 1))
      )
    )
  })

  # County view
  ck <- reactive({
    req(county())
    vo_kpis(am, cov, input$years, offs(), county())
  })
  output$c_name <- renderText(paste(county(), "County"))
  output$c_total <- renderUI(fmt(ck()$total))
  output$c_total_sub <- renderText(paste(pct(ck()$coverage_pct), "of the population covered by full-year reporters"))
  output$c_rate <- renderUI(fmt1(ck()$rate))
  output$c_change <- renderUI(span(class = change_class(ck()$change_pct), signed(ck()$change_pct)))
  output$c_change_sub <- renderText(sprintf("%s vs %s, from the %s agencies here that reported all 24 months",
                                            fmt(ck()$last12), fmt(ck()$prev12), fmt(ck()$agencies24)))
  quarterly <- reactive({
    req(county())
    quarterly_counts(monthly()$total)
  })
  output$quarterly <- renderPlotly({
    req(county())
    q <- quarterly()
    top <- plot_ly(q, x = ~as_month_date(sprintf("%s-%02d", substr(quarter, 1, 4), (as.integer(substr(quarter, 7, 7)) - 1) * 3 + 1)),
                   y = ~offenses, type = "bar", marker = list(color = blue), text = ~quarter, textposition = "none",
                   hovertemplate = "%{text}: %{y:,} reported<extra></extra>")
    with_strip(top, strip_plot(monthly()$total)) |> layout(bargap = 0.3)
  })
  output$quarterly_table <- renderReactable(
    reactable(quarterly(), pagination = FALSE, height = 360, compact = TRUE,
              columns = list(quarter = colDef("Quarter"), offenses = colDef("Reported offenses", format = colFormat(separators = TRUE))))
  )
  output$mix <- renderUI({
    req(county())
    mix_bars(offense_mix(am, input$years, offs(), county()))
  })
  output$agencies <- renderReactable({
    req(county())
    a <- agency_table(am, input$years, offs(), county())
    validate(need(!is.null(a), "No agency in this county reported in these years."))
    a$months <- paste(a$months, "of", a$possible)
    num <- function(name) colDef(name, format = colFormat(separators = TRUE))
    reactable(
      a[, c("agency", "population", "months", "offenses", OFFENSES)],
      pagination = FALSE, height = if (nrow(a) > 14) 560 else "auto", compact = TRUE,
      columns = list(agency = colDef("Agency", minWidth = 200), population = num("Population served"),
                     months = colDef("Months reported", align = "right"), offenses = num("Reported offenses"),
                     `Aggravated assault` = num("Aggravated assault"), Robbery = num("Robbery"), Rape = num("Rape"),
                     `Murder and nonnegligent manslaughter` = num("Murder"))
    )
  })

  # Forecast tab
  fc <- reactive(as.list(fc_summary[fc_summary$offense == input$fc_offense, ]))
  output$fc_alert <- renderUI({
    if (isTRUE(fc()$reliable)) return(NULL)
    div(class = "vo-alert", role = "note",
        sprintf("In the 2025 test, the forecast for %s did not clearly beat the simple rule \"%s\", or its 80%% range was not honest. It is shown for comparison; do not use it for planning.",
                tolower(fc()$offense), plain_rule(fc()$best_rule)))
  })
  output$fc_verdict <- renderUI(if (isTRUE(fc()$reliable)) span(class = "vo-badge ok", "Yes, reliable") else span(class = "vo-badge warn", "No, use with caution"))
  output$fc_mape <- renderUI(sprintf("%.1f%%", fc()$ets_mape))
  output$fc_mape_sub <- renderText(sprintf("vs %.1f%% for the better simple rule: %s", fc()$best_rule_mape, plain_rule(fc()$best_rule)))
  output$fc_cov <- renderUI(sprintf("%.1f%%", fc()$coverage80))
  output$fc_form <- renderUI(fc()$ets_form)
  output$fc_form_sub <- renderText(form_words(fc()$ets_form))
  output$fc_title <- renderText(paste0(input$fc_offense, ": reported and forecast, per month"))

  output$fc_chart <- renderPlotly({
    o <- input$fc_offense
    act <- fc_series[fc_series$offense == o, ]
    act$date <- as_month_date(act$month)
    bt <- fc_backtest[fc_backtest$offense == o & fc_backtest$model == ETS & fc_backtest$horizon == as.integer(input$fc_h), ]
    bt$date <- as_month_date(bt$month)
    fut <- fc_forecast[fc_forecast$offense == o, ]
    fut$date <- as_month_date(fut$month)
    last <- act[nrow(act), ]
    # Start the forecast ribbons and line at the last reported month so they join the data.
    start <- data.frame(date = last$date, forecast = last$n, lower80 = last$n, upper80 = last$n, lower95 = last$n, upper95 = last$n)
    band <- rbind(start, as.data.frame(fut[, names(start)]))
    range_text <- function(lo, hi) sprintf("%s to %s", fmt(lo), fmt(hi))
    plot_ly() |>
      add_ribbons(data = band, x = ~date, ymin = ~lower95, ymax = ~upper95, fillcolor = "rgba(42, 120, 214, 0.14)",
                  line = list(width = 0), hoverinfo = "skip") |>
      add_ribbons(data = band, x = ~date, ymin = ~lower80, ymax = ~upper80, fillcolor = "rgba(42, 120, 214, 0.30)",
                  line = list(width = 0), hoverinfo = "skip") |>
      add_ribbons(data = bt, x = ~date, ymin = ~lower80, ymax = ~upper80, fillcolor = "rgba(42, 120, 214, 0.30)",
                  line = list(width = 0), hoverinfo = "skip") |>
      add_lines(data = act, x = ~date, y = ~n, line = list(color = ink, width = 2),
                hovertemplate = "Reported: %{y:,}<extra></extra>") |>
      add_lines(data = bt, x = ~date, y = ~forecast, line = list(color = blue, width = 2, dash = "dash"),
                text = ~range_text(lower80, upper80),
                hovertemplate = paste0("Forecast ", input$fc_h, " ahead: %{y:,.0f}<br>80% range: %{text}<extra></extra>")) |>
      add_lines(data = band, x = ~date, y = ~forecast, line = list(color = blue, width = 2, dash = "dash"), hoverinfo = "skip") |>
      add_markers(data = fut, x = ~date, y = ~forecast, marker = list(color = blue, size = 8),
                  text = ~paste0("80% range: ", range_text(lower80, upper80), "<br>95% range: ", range_text(lower95, upper95)),
                  hovertemplate = "Forecast: %{y:,}<br>%{text}<extra></extra>") |>
      layout(hovermode = "x unified", showlegend = FALSE, font = list(color = ink), margin = list(l = 56, r = 8, t = 24, b = 30),
             xaxis = list(title = "", showgrid = FALSE, hoverformat = "%B %Y"),
             yaxis = list(title = "", gridcolor = "#eceef1", tickformat = ",", rangemode = "tozero"),
             shapes = list(list(type = "line", x0 = last$date, x1 = last$date, yref = "paper", y0 = 0, y1 = 1,
                                line = list(color = "#8b939c", width = 1))),
             annotations = list(
               list(x = min(bt$date), y = 1.04, yref = "paper", text = "2025 test", showarrow = FALSE, xanchor = "left", font = list(size = 12, color = "#55595f")),
               list(x = last$date, y = 1.04, yref = "paper", text = "Forecast", showarrow = FALSE, xanchor = "left", font = list(size = 12, color = "#55595f")))) |>
      config(displayModeBar = FALSE)
  })
  output$fc_next <- renderReactable({
    f <- fc_forecast[fc_forecast$offense == input$fc_offense, ]
    reactable(data.frame(Month = month_label(f$month), Forecast = fmt(f$forecast),
                         `80% range` = paste(fmt(f$lower80), "to", fmt(f$upper80)),
                         `95% range` = paste(fmt(f$lower95), "to", fmt(f$upper95)), check.names = FALSE),
              compact = TRUE, columns = list(Forecast = colDef(align = "right"), `80% range` = colDef(align = "right"), `95% range` = colDef(align = "right")))
  })
  output$fc_models <- renderReactable({
    a <- fc_accuracy[fc_accuracy$offense == input$fc_offense, ]
    a <- a[order(a$mape), ]
    reactable(data.frame(Model = ifelse(a$model == ETS, paste(a$model, "(used)"), a$model),
                         `Average miss` = sprintf("%.1f%%", a$mape), Bias = sprintf("%+.1f%%", a$bias_pct),
                         `80% range held` = sprintf("%.1f%%", a$coverage80), check.names = FALSE),
              compact = TRUE, rowStyle = function(i) if (a$model[i] == ETS) list(fontWeight = 600),
              columns = list(Model = colDef(minWidth = 200), `Average miss` = colDef(align = "right"),
                             Bias = colDef(align = "right"), `80% range held` = colDef(align = "right")))
  })
}

shinyApp(ui, server)
