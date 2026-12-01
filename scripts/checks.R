# Data-quality checks and small-count suppression shared by both scripts.
# Each chk_*() returns one row: check, level ("hard" stops the pipeline, "soft" is reviewed), pass, detail.

library(dplyr)

check_row <- function(check, level, pass, detail = "") {
  tibble(check = check, level = level, pass = isTRUE(pass), detail = detail)
}

# Newest file in data/raw whose name starts with `prefix` (files are dated, never overwritten).
latest_raw <- function(prefix, dir = "data/raw") {
  files <- list.files(dir, pattern = paste0("^", prefix, ".*\\.(csv|xlsx)$"), full.names = TRUE)
  if (length(files) == 0) stop("No file starting with '", prefix, "' in ", dir, ". See data/raw/README.md.")
  files[which.max(file.mtime(files))]
}

# --- hard checks: a failure means the data cannot be published as-is ---

chk_columns <- function(df, required) {
  missing <- setdiff(required, names(df))
  check_row("required columns present", "hard", length(missing) == 0,
            if (length(missing)) paste("missing:", toString(missing)) else "")
}

chk_unique <- function(df, key) {
  dups <- nrow(df) - nrow(distinct(df, across(all_of(key))))
  check_row(paste("unique on", toString(key)), "hard", dups == 0, paste(dups, "duplicate rows"))
}

chk_allowed <- function(df, col, allowed) {
  bad <- setdiff(unique(na.omit(df[[col]])), allowed)
  check_row(paste(col, "values allowed"), "hard", length(bad) == 0,
            if (length(bad)) paste("unexpected:", toString(head(bad, 10))) else "")
}

chk_range <- function(df, col, min, max) {
  x <- df[[col]]
  bad <- sum(!is.na(x) & (x < min | x > max))
  check_row(paste(col, "in", min, "to", max), "hard", bad == 0, paste(bad, "out of range"))
}

# Rows where `before` is after `after` (e.g. custody start after date of death).
chk_order <- function(df, before, after) {
  bad <- sum(df[[before]] > df[[after]], na.rm = TRUE)
  check_row(paste(before, "<=", after), "hard", bad == 0, paste(bad, "rows out of order"))
}

# Outputs must never carry direct identifiers (privacy, RFP §3).
chk_no_identifiers <- function(df, identifiers, name) {
  found <- intersect(identifiers, names(df))
  check_row(paste(name, "has no identifiers"), "hard", length(found) == 0, toString(found))
}

chk_reconcile <- function(actual, expected, label) {
  check_row(paste("reconcile:", label), "hard", isTRUE(all.equal(actual, expected)),
            paste("got", actual, "expected", expected))
}

# --- soft checks / profiles: shown in the report for a human to review ---

# Share of missing values per column, optionally within groups (e.g. by year).
missing_by <- function(df, by = NULL) {
  df |>
    group_by(across(all_of(by))) |>
    summarise(across(everything(), ~ mean(is.na(.x))), n = n(), .groups = "drop")
}

# Category labels that only differ by case/spacing ("White" vs "white ") are probably the same value.
label_variants <- function(df, cols) {
  bind_rows(lapply(cols, function(col) {
    tibble(column = col, value = unique(na.omit(as.character(df[[col]])))) |>
      mutate(norm = tolower(trimws(value))) |>
      group_by(column, norm) |>
      filter(n() > 1) |>
      ungroup()
  }))
}

# Year-over-year changes bigger than `threshold` (as a share) on groups with at least `min_n`.
yoy_flags <- function(counts, value = "n", threshold = 0.5, min_n = 10) {
  counts |>
    arrange(year) |>
    mutate(prev = lag(.data[[value]]), change = .data[[value]] / prev - 1) |>
    filter(!is.na(change), prev >= min_n, abs(change) > threshold)
}

# Calendar months between the first and last date that have no records (possible reporting gaps).
month_gaps <- function(dates) {
  months <- format(dates[!is.na(dates)], "%Y-%m")
  if (length(months) == 0) return(character())
  all_months <- format(seq(as.Date(paste0(min(months), "-01")), as.Date(paste0(max(months), "-01")), by = "month"), "%Y-%m")
  setdiff(all_months, months)
}

# Small-count suppression for public tables (RFP §3: ICJIA-approved suppression rules).
# Counts from 1 to below-1 become NA and are flagged; zeros are kept because they reveal no one.
# shortcut: primary suppression only. A suppressed cell can be back-calculated from a published total,
# so add complementary suppression (or drop totals) once ICJIA confirms its rule.
suppress_small <- function(df, col = "n", below) {
  hide <- !is.na(df[[col]]) & df[[col]] > 0 & df[[col]] < below
  df[[col]][hide] <- NA
  df$suppressed <- hide
  df
}
