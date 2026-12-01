# Illinois deaths in custody dashboard. Design: prototype/index.html and docs/viz-plan.md.
# Shiny loads R/calc.R before this file runs.

library(shiny)
library(bslib)
library(leaflet)
library(plotly)
library(reactable)

deaths <- read_deaths()
notes <- with(readr::read_csv("data/data_notes.csv", show_col_types = FALSE), setNames(value, key))
counties <- paste(readLines("illinois_counties.geojson", warn = FALSE), collapse = "")

by_count <- function(x) names(sort(table(x), decreasing = TRUE))
manners <- by_count(deaths$manner)
types <- by_count(deaths$agency_type)
years <- range(deaths$year)
last_month <- format(max(deaths$death_date), "%Y-%m")
# Categorical slots from the dataviz reference palette, checked with its colorblind validator.
# Fixed by overall frequency, so a manner keeps its color when others are unchecked.
manner_colors <- setNames(c("#2a78d6", "#eb6834", "#1baf7a", "#eda100", "#e87ba4", "#008300")[seq_along(manners)], manners)
bar_grey <- "#cfd3d8"
blue <- "#2a78d6"

fmt <- function(x) format(x, big.mark = ",")
fmt_day <- function(d) sub(" 0", " ", format(d, "%b %d, %Y"))
signed <- function(v) if (is.na(v)) "n/a" else sprintf("%+.1f%%", v)
change_class <- function(v) if (is.na(v) || v == 0) "" else if (v > 0) "up" else "down"
circle_radius <- function(n, max_n) 3 + 20 * sqrt(n / max_n)

# A checkbox list with a Select all box above it, inside a labeled fieldset.
pick_list <- function(id, label, choices) {
  tags$fieldset(
    tags$legend(label),
    div(class = "select-all", checkboxInput(paste0(id, "_all"), "Select all", TRUE)),
    checkboxGroupInput(id, NULL, choices, selected = choices)
  )
}

kpi <- function(title, id, ...) {
  div(class = "dic-card", h3(title), div(class = "dic-big", uiOutput(id, inline = TRUE)), div(class = "dic-sub", ...))
}
panel <- function(title, ...) div(class = "dic-panel", h2(title), ...)
note <- function(...) p(class = "dic-note", ...)

# Small HTML bars: label, count and percent as text, so color carries no meaning on its own.
demo_bars <- function(df) {
  lapply(seq_len(nrow(df)), function(i) {
    div(class = "demo-row",
        span(df$category[i]),
        span(class = "val", strong(fmt(df$deaths[i])), sprintf(" · %.1f%%", df$share[i])),
        div(class = "trk", div(class = "bar", style = sprintf("width:%s%%;background:%s", df$share[i],
                                                              if (df$category[i] == "Unknown") bar_grey else blue))))
  })
}

table_toggle <- function(id) tags$details(class = "dic-note", tags$summary("Show the numbers as a table"), reactableOutput(id))

# Layout and type follow prototype/index.html, in light colors.
css <- "
body { background: #f4f5f7; color: #1a1a1a; }
.dic { display: grid; gap: 24px; padding: 24px 16px; max-width: 1600px; margin: 0 auto; }
.dic h1 { font-family: Georgia, 'Times New Roman', serif; font-weight: 400; font-size: 2rem; margin: 0; line-height: 1.1; }
.dic-lede { margin: 6px 0 0; color: #55595f; max-width: 75ch; }
.dic-lede strong { color: #1a1a1a; font-weight: 600; }
.dic-kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(190px, 1fr)); gap: 16px; }
.dic-card, .dic-panel { background: #fff; border: 1px solid #e3e5e8; border-radius: 8px; min-width: 0; }
.dic-card { padding: 20px; display: grid; gap: 4px; align-content: start; }
.dic-card h3 { margin: 0; font-size: .85rem; font-weight: 500; color: #55595f; }
.dic-big { font-family: Georgia, 'Times New Roman', serif; font-size: 2rem; line-height: 1.1; font-variant-numeric: tabular-nums; overflow-wrap: anywhere; }
.dic-sub { font-size: .85rem; color: #55595f; }
.up { color: #b3261e; } .down { color: #1e6b34; }
.dic-main { display: grid; gap: 16px; grid-template-columns: minmax(0, 1fr); }
@media (min-width: 760px) { .dic-main { grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); } .dic-filters { grid-column: 1 / -1; } }
@media (min-width: 1180px) { .dic-main { grid-template-columns: 230px minmax(0, 1fr) minmax(0, 1.25fr); } .dic-filters { grid-column: auto; } }
@media (min-width: 1180px) { .dic-main.fac { grid-template-columns: 230px minmax(0, 1.5fr) minmax(0, 1fr); } }
.dic-panel { padding: 16px; }
.dic-panel h2 { margin: 0 0 8px; font-size: 1rem; font-weight: 600; }
.dic-filters { display: grid; gap: 16px; align-content: start; }
.dic-filters fieldset, .dic-filters > div { min-width: 0; }
.dic-filters .shiny-input-container { width: 100%; }
.dic-legend { display: flex; flex-wrap: wrap; gap: 4px 14px; margin: 0 0 8px; padding: 0; list-style: none; font-size: .85rem; }
.dic-legend li { display: flex; align-items: center; gap: 6px; }
.dic-legend i { display: inline-block; width: 14px; height: 3px; border-radius: 2px; }
.dic-legend i.sq { width: 10px; height: 10px; }
@media (min-width: 760px) and (max-width: 1179px) { .dic-filters { grid-template-columns: repeat(3, minmax(0, 1fr)); } }
.dic-filters fieldset legend, .dic-filters .control-label { font-size: .85rem; font-weight: 500; color: #55595f; margin-bottom: 4px; }
.dic-filters .form-group { margin-bottom: 0; }
/* Every checkbox label in the filters uses the same font, size and weight, Select all included. */
.dic-filters .checkbox, .dic-filters .checkbox label { font: inherit; font-size: .9rem; font-weight: 400; margin: 0; }
.select-all { border-bottom: 1px solid #e3e5e8; padding-bottom: 4px; margin-bottom: 6px; }
/* Year block order as in the prototype: label, selected range, slider, end years. */
.dic-years { display: flex; flex-direction: column; }
.dic-years .shiny-input-container { display: contents; }
.dic-years .control-label { order: 1; }
.dic-yearval { order: 2; font-weight: 600; }
.dic-years .irs { order: 3; }
.dic-ends { order: 4; display: flex; justify-content: space-between; font-size: .85rem; color: #55595f; }
.irs--shiny .irs-from, .irs--shiny .irs-to, .irs--shiny .irs-single, .irs--shiny .irs-grid { display: none; }
.irs--shiny .irs-min, .irs--shiny .irs-max { top: 38px; background: none; color: #55595f; font-size: .85rem; }
.irs--shiny .irs-line { background: #e3e5e8; border: 0; height: 4px; top: 25px; }
.irs--shiny .irs-bar { background: #1a1a1a; border: 0; height: 4px; top: 25px; }
.irs--shiny .irs-handle { background: #1a1a1a; border: 3px solid #fff; box-shadow: 0 0 0 1px #1a1a1a; width: 20px; height: 20px; top: 17px; }
.dic-note { font-size: .85rem; color: #55595f; margin: 8px 0 0; }
.leaflet-container { background: #fff; }
.size-key { background: none; box-shadow: none; font-size: .8rem; color: #55595f; }
.size-key svg text { fill: #55595f; }
.demo-row { display: grid; grid-template-columns: minmax(0, 1fr) auto; gap: 2px 10px; margin-bottom: 14px; font-size: .9rem; }
.demo-row .val { color: #55595f; white-space: nowrap; }
.demo-row .val strong { color: #1a1a1a; font-weight: 500; }
.demo-row .trk { grid-column: 1 / -1; height: 14px; background: #eceef1; border-radius: 3px; }
.demo-row .bar { height: 100%; border-radius: 3px; }
.dic-demo h3 { margin: 16px 0 12px; padding-bottom: 6px; border-bottom: 1px solid #e3e5e8; font-size: 1rem; font-weight: 700; }
.dic-back { justify-self: start; }
.link { background: none; border: 0; padding: 0; text-align: left; text-decoration: underline; text-decoration-color: #c4c8ce; text-underline-offset: 3px; color: inherit; }
.narr { min-width: 280px; max-width: 60ch; white-space: pre-line; }
.dic-foot { font-size: .85rem; color: #55595f; }
"

# On a view change: give the facility view its own column widths, and move focus (and scroll) to the back button.
focus_js <- "$(document).on('shiny:value', function(e) {
  if (e.name !== 'view') return;
  $('.dic-main').toggleClass('fac', e.value === 'facility');
  if (e.value === 'facility') setTimeout(function() { document.getElementById('back').focus(); }, 50);
});"

# Each part shows on one view only; `output.view` is 'overview' or 'facility'.
on_view <- function(view, ...) conditionalPanel(sprintf("output.view == '%s'", view), ...)

filters <- div(
  class = "dic-panel dic-filters",
  div(class = "dic-years",
      sliderInput("years", "Years", min = years[1], max = years[2], value = years, step = 1, sep = ""),
      div(class = "dic-yearval", textOutput("years_label", inline = TRUE)),
      div(class = "dic-ends", span(years[1]), span(years[2]))),
  pick_list("manner", "Manner of death", manners),
  pick_list("type", "Agency type", types)
)

overview_head <- tagList(
  tags$header(h1("Illinois deaths in custody"), uiOutput("lede")),
  div(class = "dic-kpis",
      kpi("Total deaths, selected years", "k_total", "Changes with every filter"),
      kpi("Last 12 months vs average 12 months", "k_change", textOutput("k_change_sub", inline = TRUE)),
      kpi("Most common manner of death, last 12 months", "k_manner", textOutput("k_manner_sub", inline = TRUE)),
      kpi("Median age at death", "k_age", "Selected years and categories"))
)

facility_head <- tagList(
  tags$header(style = "display: grid; gap: 8px;",
              actionButton("back", "← All facilities", class = "btn-outline-secondary btn-sm dic-back"),
              h1(textOutput("f_name", inline = TRUE)),
              p(class = "dic-lede", textOutput("f_where", inline = TRUE))),
  div(class = "dic-kpis",
      kpi("Total deaths at this facility, selected years", "f_total", "Changes with every filter"),
      kpi("Last 12 months vs average 12 months", "f_change", textOutput("f_change_sub", inline = TRUE)))
)

about <- tags$footer(
  class = "dic-foot",
  p(sprintf("Source: ICJIA's public Reporting of Deaths in Custody Act file (%s), checked and standardized by this project's notebook. Data run through %s; %s is a partial year. Processed %s.",
            notes[["source_file"]], fmt_day(as.Date(notes[["data_through"]])), notes[["partial_year"]], notes[["pipeline_run"]])),
  tags$details(
    tags$summary("Definitions and limitations"),
    tags$ul(
      tags$li("Counts, not rates: no custody population is available."),
      tags$li("\"Not reported\" means the manner of death field was blank. \"Unknown\" agency type means the report named no agency type."),
      tags$li("The 12-month comparison always uses the latest 12 months in the data, whatever years are selected, and follows the manner and agency type filters. The average is all deaths before that window divided by the months they cover, times 12."),
      tags$li(sprintf("Records with no date of death (%s) and %s test record are left out.", notes[["records_without_death_date"]], notes[["records_excluded_test"]])),
      tags$li("Reporting changed over time. Sheriff's offices reported 2 deaths in 2017 and police departments none, which looks like a reporting gap. The Reporting of Deaths in Custody Act was enacted in 2021, and most reports before 2022 have no narrative."),
      tags$li("Map locations are approximate: the town where the facility or agency is, not its street address.")
    )
  )
)

ui <- page_fluid(
  title = "Illinois deaths in custody",
  theme = bs_theme(version = 5, preset = "bootstrap"),
  lang = "en",
  tags$head(tags$style(css), tags$script(focus_js)),
  div(style = "display: none;", textOutput("view")),
  div(
    class = "dic",
    on_view("overview", overview_head),
    on_view("facility", facility_head),
    div(
      class = "dic-main",
      filters,
      on_view("overview",
              panel("Where deaths occurred",
                    leafletOutput("map", height = 520),
                    note("Each circle is a facility or agency; size and shade show its deaths. Click one to open it, or use the facility table below. Locations are town-level, not exact addresses. ",
                         textOutput("unmapped", inline = TRUE)))),
      on_view("overview",
              panel("Deaths by month",
                    uiOutput("trend_legend"),
                    plotlyOutput("trend", height = 440),
                    note("Bars show all deaths in each month for the selected filters; each line is one manner of death. Hover for a month's numbers."),
                    table_toggle("trend_table"))),
      on_view("facility",
              panel("Deaths by quarter at this facility",
                    plotlyOutput("quarterly", height = 440),
                    note("Each bar is all deaths at this facility in one quarter, for the selected filters. Hover for a quarter's count."),
                    table_toggle("quarterly_table"))),
      on_view("facility",
              div(class = "dic-panel dic-demo",
                  h2("Deaths by demographic"),
                  h3("Sex"), uiOutput("f_sex"),
                  h3("Race"), uiOutput("f_race"),
                  note("Share of deaths at this facility in the selected years and categories. Counts, not rates.")))
    ),
    on_view("overview",
            panel("Deaths by facility",
                  note("Select a facility to see each death there."),
                  reactableOutput("facilities"))),
    on_view("facility",
            panel("Each death at this facility",
                  reactableOutput("f_deaths"),
                  note("Narratives are as ICJIA published them, with names and other details already redacted. Most reports before 2022 have none."))),
    about
  )
)

server <- function(input, output, session) {
  # Keep each Select all box in step with its list, without the two updates undoing each other.
  sync_all <- function(id, choices) {
    all_id <- paste0(id, "_all")
    observeEvent(input[[all_id]], {
      full <- length(input[[id]]) == length(choices)
      if (input[[all_id]] && !full) updateCheckboxGroupInput(session, id, selected = choices)
      if (!input[[all_id]] && full) updateCheckboxGroupInput(session, id, selected = character(0))
    }, ignoreInit = TRUE)
    observeEvent(input[[id]], updateCheckboxInput(session, all_id, value = length(input[[id]]) == length(choices)),
                 ignoreNULL = FALSE, ignoreInit = TRUE)
  }
  sync_all("manner", manners)
  sync_all("type", types)

  sel <- reactive(filter_deaths(deaths, input$years, input$manner, input$type))
  k <- reactive(overview_kpis(deaths, input$years, input$manner, input$type))
  fac <- reactive(facility_table(sel()))
  monthly <- reactive(monthly_counts(sel(), input$years, last_month, intersect(manners, input$manner)))

  facility <- reactiveVal(NULL)
  output$view <- renderText(if (is.null(facility())) "overview" else "facility")
  outputOptions(output, "view", suspendWhenHidden = FALSE)
  observeEvent(input$pick, facility(input$pick))
  observeEvent(input$map_marker_click, facility(input$map_marker_click$id))
  observeEvent(input$back, facility(NULL))

  # Overview
  output$lede <- renderUI(p(strong(fmt(k()$total)), " people died in custody in the selected years and categories. The last 12 months had ",
                            strong(fmt(k()$last12)), " deaths, ", strong(signed(k()$change_pct)), " compared with the average 12 months before them."))
  output$k_total <- renderUI(fmt(k()$total))
  output$k_change <- renderUI(span(class = change_class(k()$change_pct), signed(k()$change_pct)))
  output$k_change_sub <- renderText(sprintf("%s deaths vs an average of %.1f; %s to %s", fmt(k()$last12), k()$avg12, fmt_day(k()$start), fmt_day(k()$end)))
  output$k_manner <- renderUI(k()$top_manner)
  output$k_manner_sub <- renderText(paste(fmt(k()$top_manner_n), "deaths"))
  output$k_age <- renderUI(if (is.na(k()$median_age)) "n/a" else k()$median_age)
  output$unmapped <- renderText(sprintf("%s deaths with no known location count in the figures and the table but are not drawn.", fmt(k()$unmapped)))

  output$years_label <- renderText(if (input$years[1] == input$years[2]) input$years[1] else paste(input$years[1], "to", input$years[2]))

  output$map <- renderLeaflet({
    pts <- fac()[!is.na(fac()$lat), ]
    m <- leaflet(options = leafletOptions(attributionControl = FALSE, zoomControl = FALSE, scrollWheelZoom = FALSE, zoomSnap = 0.25)) |>
      addGeoJSON(counties, color = "#d5d8dc", weight = 0.8, fillColor = "#f4f5f7", fillOpacity = 1)
    if (!nrow(pts)) return(m)
    max_n <- max(pts$deaths)
    shade <- colorNumeric(c("#86b6ef", "#184f95"), c(0, max_n))
    labels <- sprintf("<strong>%s</strong><br>%s %s · %s<br>Most common: %s<br>Click for this facility",
                      htmltools::htmlEscape(pts$facility), fmt(pts$deaths), ifelse(pts$deaths == 1, "death", "deaths"),
                      pts$agency_type, pts$top_manner)
    # Size key: the largest facility and a quarter of it, drawn the same way as the map circles.
    key <- c(max_n, max(1, round(max_n / 4)))
    r <- circle_radius(key, max_n)
    key_svg <- sprintf('<svg width="150" height="%d" role="img" aria-label="Circle size key">%s</svg>', round(2 * sum(r) + 16),
                       paste(sprintf('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s" fill-opacity="0.9" stroke="#fff" stroke-width="1.5"/><text x="%.1f" y="%.1f" dominant-baseline="middle">%s deaths</text>',
                                     r[1], c(r[1], 2 * r[1] + 8 + r[2]), r, shade(key), 2 * r[1] + 8, c(r[1], 2 * r[1] + 8 + r[2]), fmt(key)),
                             collapse = ""))
    m |>
      addCircleMarkers(data = pts[order(-pts$deaths), ], lng = ~lon, lat = ~lat, layerId = ~facility,
                       radius = ~circle_radius(deaths, max_n),
                       fillColor = ~shade(deaths), fillOpacity = 0.9, color = "#fff", weight = 1.5, opacity = 1,
                       label = lapply(labels[order(-pts$deaths)], HTML)) |>
      addControl(HTML(key_svg), position = "bottomleft", className = "size-key")
  })

  output$trend_legend <- renderUI({
    item <- function(label, color, cls = NULL) tags$li(tags$i(class = cls, style = paste0("background:", color)), label)
    tags$ul(class = "dic-legend",
            item("All selected deaths", bar_grey, "sq"),
            lapply(intersect(manners, input$manner), function(m) item(m, manner_colors[[m]])))
  })
  output$trend <- renderPlotly({
    t <- monthly()$total
    t$date <- as.Date(paste0(t$month, "-01"))
    b <- monthly()$by_manner
    b$date <- as.Date(paste0(b$month, "-01"))
    p <- plot_ly(t, x = ~date, y = ~deaths, type = "bar", name = "All selected deaths", marker = list(color = bar_grey),
                 hovertemplate = "%{y}")
    for (m in unique(b$manner)) {
      p <- add_lines(p, data = b[b$manner == m, ], x = ~date, y = ~deaths, name = m, inherit = FALSE,
                     line = list(width = 2, color = manner_colors[[m]]), hovertemplate = "%{y}")
    }
    p |>
      layout(hovermode = "x unified", showlegend = FALSE, font = list(color = "#1a1a1a"), margin = list(l = 40, r = 8, t = 8, b = 30),
             xaxis = list(title = "", hoverformat = "%B %Y", showgrid = FALSE), yaxis = list(title = "", gridcolor = "#eceef1"),
             bargap = 0.15) |>
      config(displayModeBar = FALSE)
  })
  output$trend_table <- renderReactable({
    wide <- tidyr::pivot_wider(monthly()$by_manner, names_from = manner, values_from = deaths)
    reactable(merge(monthly()$total, wide, by = "month") |> dplyr::rename(Month = month, `All selected deaths` = deaths),
              pagination = FALSE, height = 360, compact = TRUE)
  })

  output$facilities <- renderReactable({
    reactable(
      fac()[, c("facility", "deaths", "top_manner", "agency_type", "last_death")],
      pagination = FALSE, height = if (nrow(fac()) > 12) 440 else "auto", compact = TRUE,
      columns = list(
        facility = colDef("Facility or agency", minWidth = 220, cell = function(value) {
          tags$button(type = "button", class = "link", value,
                      onclick = sprintf("Shiny.setInputValue('pick', %s, {priority: 'event'});",
                                        jsonlite::toJSON(value, auto_unbox = TRUE)))
        }),
        deaths = colDef("Deaths", format = colFormat(separators = TRUE)),
        top_manner = colDef("Most common manner", minWidth = 180),
        agency_type = colDef("Agency type"),
        last_death = colDef("Most recent death", cell = function(value) fmt_day(value))
      )
    )
  })

  # Facility view
  fk <- reactive({
    req(facility())
    facility_kpis(deaths, facility(), input$years, input$manner, input$type)
  })
  fsel <- reactive({
    req(facility())
    filter_deaths(deaths, input$years, input$manner, input$type, facility())
  })
  quarterly <- reactive(quarterly_counts(monthly_counts(fsel(), input$years, last_month, manners)$total))

  output$f_name <- renderText(fk()$facility)
  output$f_where <- renderText(sprintf("%s in %s County. Figures follow the filters on the left.", fk()$agency_type, fk()$county))
  output$f_total <- renderUI(fmt(fk()$total))
  output$f_change <- renderUI(span(class = change_class(fk()$change_pct), signed(fk()$change_pct)))
  output$f_change_sub <- renderText(sprintf("%s deaths vs an average of %.1f; same 12-month window as the overview", fmt(fk()$last12), fk()$avg12))
  output$f_sex <- renderUI(demo_bars(demo_table(fsel(), "sex", c("Male", "Female", "Unknown"))))
  output$f_race <- renderUI(demo_bars(demo_table(fsel(), "race")))

  output$quarterly <- renderPlotly({
    plot_ly(quarterly(), x = ~quarter, y = ~deaths, type = "bar", marker = list(color = blue),
            hovertemplate = "%{x}: %{y} deaths<extra></extra>") |>
      layout(margin = list(l = 40, r = 8, t = 8, b = 30), xaxis = list(title = "", nticks = 12),
             yaxis = list(title = "", tickformat = "d", gridcolor = "#eceef1")) |>
      config(displayModeBar = FALSE)
  })
  output$quarterly_table <- renderReactable(
    reactable(quarterly(), pagination = FALSE, height = 360, compact = TRUE,
              columns = list(quarter = colDef("Quarter"), deaths = colDef("Deaths")))
  )

  output$f_deaths <- renderReactable({
    d <- fsel()[order(fsel()$death_date, decreasing = TRUE),
                c("death_date", "manner", "location", "age", "sex", "race", "ethnicity", "narrative", "record_id")]
    reactable(
      d, pagination = FALSE, height = if (nrow(d) > 10) 640 else "auto", compact = TRUE, wrap = TRUE,
      columns = list(
        death_date = colDef("Date of death", minWidth = 120, cell = function(value) fmt_day(value)),
        manner = colDef("Manner of death", minWidth = 160),
        location = colDef("Where the event happened", minWidth = 160),
        age = colDef("Age", na = "—", minWidth = 60),
        sex = colDef("Sex", minWidth = 80),
        race = colDef("Race", minWidth = 100),
        ethnicity = colDef("Ethnicity", minWidth = 120),
        narrative = colDef("Narrative from the report", minWidth = 320, cell = function(value) {
          if (is.na(value)) return(span(class = "text-muted", "None in the report"))
          tags$details(tags$summary(sprintf("Read narrative (%s characters)", fmt(nchar(value)))), div(class = "narr", value))
        }),
        record_id = colDef("ICJIA record", minWidth = 90)
      )
    )
  })
}

shinyApp(ui, server)
