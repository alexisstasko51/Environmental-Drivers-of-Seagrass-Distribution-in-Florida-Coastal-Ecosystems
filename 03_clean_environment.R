# R/03_clean_environment.R
# ---------------------------------------------------------------------------
# Clean SEACAR Program 3 (NOAA AOML South Florida Program) water chemistry.
#
# Input:  data/raw/seacar_3/<file>.csv  (or .xlsx)
# Output: data/processed/environment_clean.csv
#
# Columns produced (consumed by 04_join_and_eda.R):
#   station, latitude, longitude, date, year,
#   temperature, salinity, chlorophyll_a,
#   ammonium, nitrate_nitrite, soluble_reactive_phosphate,
#   total_suspended_solids, din, srp
#
# NOTE: column names vary between SEACAR export versions. Inspect the file
# and edit the COLUMN MAPPING block before running.
# ---------------------------------------------------------------------------

library(tidyverse)
library(here)
library(readxl)
library(janitor)
library(fs)

# --- 1. Locate and read the raw file ---------------------------------------

raw_dir   <- here("data", "raw", "seacar_3")
raw_files <- dir_ls(raw_dir, regexp = "\\.(xlsx|xls|csv)$")

if (length(raw_files) == 0) {
  stop("No data file found in ", raw_dir,
       ".\nRun R/01_download.R and follow its instructions first.")
}
if (length(raw_files) > 1) {
  warning("Multiple files found; using the first:\n  ", raw_files[1])
}
raw_path <- raw_files[1]
message("Reading: ", raw_path)

if (grepl("\\.csv$", raw_path)) {
  env_raw <- read_csv(raw_path, show_col_types = FALSE) |> clean_names()
} else {
  message("Sheets found: ", paste(excel_sheets(raw_path), collapse = ", "))
  env_raw <- read_excel(raw_path, sheet = 1) |> clean_names()
}

message("\nColumns in the raw file:")
print(names(env_raw))

# --- 2. COLUMN MAPPING (EDIT THIS BLOCK) -----------------------------------
# Replace each string with the actual column name printed above.
# Set a value to NA if that variable is not in the export.

col_station <- "station"
col_lat     <- "latitude"
col_lon     <- "longitude"
col_date    <- "date"

col_temp    <- "temperature"
col_sal     <- "salinity"
col_chla    <- "chlorophyll_a"
col_nh4     <- "ammonium"                # NH4
col_no3     <- "nitrate_nitrite"         # NO3 + NO2
col_srp     <- "soluble_reactive_phosphate"
col_tss     <- "total_suspended_solids"  # turbidity proxy

# Required: we cannot spatially join without coordinates or a date.
required <- c(col_lat, col_lon, col_date)
missing  <- setdiff(required, names(env_raw))
if (length(missing) > 0) {
  stop(
    "These mapped columns are not in the file: ",
    paste(missing, collapse = ", "),
    "\nAvailable columns: ",
    paste(names(env_raw), collapse = ", ")
  )
}

# Helper: pull a column by mapped name, returning all-NA if unmapped/absent.
pull_num <- function(df, colname) {
  if (is.na(colname) || !colname %in% names(df)) return(rep(NA_real_, nrow(df)))
  suppressWarnings(as.numeric(df[[colname]]))
}
pull_chr <- function(df, colname) {
  if (is.na(colname) || !colname %in% names(df)) return(rep(NA_character_, nrow(df)))
  as.character(df[[colname]])
}

# --- 3. Rename to standard names -------------------------------------------

env <- tibble(
  station                  = pull_chr(env_raw, col_station),
  latitude                 = pull_num(env_raw, col_lat),
  longitude                = pull_num(env_raw, col_lon),
  date_raw                 = env_raw[[col_date]],
  temperature              = pull_num(env_raw, col_temp),
  salinity                 = pull_num(env_raw, col_sal),
  chlorophyll_a            = pull_num(env_raw, col_chla),
  ammonium                 = pull_num(env_raw, col_nh4),
  nitrate_nitrite          = pull_num(env_raw, col_no3),
  soluble_reactive_phosphate = pull_num(env_raw, col_srp),
  total_suspended_solids   = pull_num(env_raw, col_tss)
)

# --- 4. Parse dates --------------------------------------------------------

parse_dates <- function(x) {
  if (inherits(x, "Date"))    return(x)
  if (inherits(x, "POSIXct")) return(as.Date(x))
  if (is.numeric(x))          return(janitor::excel_numeric_to_date(x))
  suppressWarnings(as.Date(x, tryFormats = c(
    "%Y-%m-%d", "%m/%d/%Y", "%d/%m/%Y", "%Y/%m/%d", "%m-%d-%Y"
  )))
}

env <- env |>
  mutate(date = parse_dates(date_raw), year = year(date)) |>
  select(-date_raw)

# --- 5. Clean coordinates and filter implausible rows ----------------------

# Florida range sanity filter: lon ~ -88 to -80, lat ~ 24 to 31.
# If your data are not Florida, widen these bounds.
env <- env |>
  filter(
    !is.na(latitude),  !is.na(longitude), !is.na(date),
    between(longitude, -88, -80),
    between(latitude,   24,  31)
  )

if (nrow(env) == 0) {
  stop("No rows survived coordinate filtering. Check latitude/longitude ",
       "columns and units (should be decimal degrees, e.g. 29.5, -83.1).")
}

# --- 6. Derive DIN and SRP ------------------------------------------------

env <- env |>
  mutate(
    din = rowSums(cbind(ammonium, nitrate_nitrite), na.rm = TRUE),
    din = ifelse(is.na(ammonium) & is.na(nitrate_nitrite), NA_real_, din),
    srp = soluble_reactive_phosphate
  )

# --- 7. Drop rows with no environmental signal at all ---------------------

env <- env |>
  filter(
    !(is.na(temperature) & is.na(salinity) & is.na(chlorophyll_a) &
      is.na(din) & is.na(srp) & is.na(total_suspended_solids))
  )

message(
  "Rows retained: ", nrow(env),
  " | stations: ", n_distinct(env$station, na.rm = TRUE),
  " | years: ", paste(range(env$year, na.rm = TRUE), collapse = "-")
)

# --- 8. Write output ------------------------------------------------------

write_csv(env, here("data", "processed", "environment_clean.csv"))
message("Wrote data/processed/environment_clean.csv (", nrow(env), " rows)")

# --- 9. Sanity checks -----------------------------------------------------

message("\n--- Sanity checks ---")
coverage <- env |>
  summarise(across(
    c(temperature, salinity, chlorophyll_a, din, srp, total_suspended_solids),
    ~ round(100 * mean(!is.na(.x)), 1)
  ))
print(coverage)
message("\n(% non-missing per variable)")
message("\nNext: run R/04_join_and_eda.R")
