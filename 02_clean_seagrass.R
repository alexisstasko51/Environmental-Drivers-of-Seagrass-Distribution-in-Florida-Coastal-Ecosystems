# R/02_clean_seagrass.R
# ---------------------------------------------------------------------------
# Clean and harmonize SEACAR Program 560 seagrass data.
#
# Input:  data/raw/seacar_560/<file>.xlsx  (or .csv)
# Output: data/processed/seagrass_species.csv  (site x species, for RDA)
#         data/processed/seagrass_total.csv    (site x date, for GAMs)
#
# NOTE: SEACAR column names vary between export versions. Before running
# this script for the first time, inspect the file and edit the COLUMN
# MAPPING block in section 2 below.
# ---------------------------------------------------------------------------

library(tidyverse)
library(here)
library(readxl)
library(janitor)
library(fs)

# --- 1. Locate and read the raw file ---------------------------------------

raw_dir   <- here("data", "raw", "seacar_560")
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
  sav_raw <- read_csv(raw_path, show_col_types = FALSE) |> clean_names()
} else {
  message("Sheets found: ", paste(excel_sheets(raw_path), collapse = ", "))
  # change the sheet argument if the SAV data is not on the first sheet
  sav_raw <- read_excel(raw_path, sheet = 1) |> clean_names()
}

message("\nColumns in the raw file:")
print(names(sav_raw))

# --- 2. COLUMN MAPPING (EDIT THIS BLOCK) -----------------------------------
# Replace each string with the actual column name from the list printed
# above. The defaults are common SEACAR export names; they will probably
# not match exactly.
#
# If a column does not exist in your export (e.g. no separate percent-cover
# column), set it to NA.

col_site     <- "site"            # site / station identifier
col_lat      <- "latitude"        # decimal degrees
col_lon      <- "longitude"       # decimal degrees
col_date     <- "date"            # sampling date
col_species  <- "species"         # species name or code
col_cover_pc <- "percent_cover"   # true percent cover (2022+); NA if absent
col_cover_bb <- "cover_class"     # Braun-Blanquet class;       NA if absent
col_temp     <- "temperature"     # in-situ water temperature
col_sal      <- "salinity"        # in-situ salinity
col_do       <- "dissolved_oxygen"
col_ph       <- "ph"

# Fail loudly if the required mappings don't exist in the file.
required <- c(col_site, col_lat, col_lon, col_date, col_species)
missing  <- setdiff(required, names(sav_raw))
if (length(missing) > 0) {
  stop(
    "These mapped columns are not in the file: ",
    paste(missing, collapse = ", "),
    "\nAvailable columns: ",
    paste(names(sav_raw), collapse = ", ")
  )
}

# --- 3. Rename to standard names -------------------------------------------

sav <- sav_raw |>
  transmute(
    site      = as.character(.data[[col_site]]),
    latitude  = as.numeric(.data[[col_lat]]),
    longitude = as.numeric(.data[[col_lon]]),
    date_raw  = .data[[col_date]],
    species   = as.character(.data[[col_species]]),
    cover_pc  = if (!is.na(col_cover_pc) && col_cover_pc %in% names(sav_raw))
                  suppressWarnings(as.numeric(.data[[col_cover_pc]])) else NA_real_,
    cover_bb  = if (!is.na(col_cover_bb) && col_cover_bb %in% names(sav_raw))
                  as.character(.data[[col_cover_bb]]) else NA_character_,
    temperature      = if (!is.na(col_temp) && col_temp %in% names(sav_raw))
                         suppressWarnings(as.numeric(.data[[col_temp]])) else NA_real_,
    salinity         = if (!is.na(col_sal) && col_sal %in% names(sav_raw))
                         suppressWarnings(as.numeric(.data[[col_sal]])) else NA_real_,
    dissolved_oxygen = if (!is.na(col_do) && col_do %in% names(sav_raw))
                         suppressWarnings(as.numeric(.data[[col_do]])) else NA_real_,
    ph               = if (!is.na(col_ph) && col_ph %in% names(sav_raw))
                         suppressWarnings(as.numeric(.data[[col_ph]])) else NA_real_
  )

# --- 4. Parse dates --------------------------------------------------------
# Excel exports sometimes store dates as serial numbers.

parse_dates <- function(x) {
  if (inherits(x, "Date"))     return(x)
  if (inherits(x, "POSIXct"))  return(as.Date(x))
  if (is.numeric(x))           return(janitor::excel_numeric_to_date(x))
  suppressWarnings(as.Date(x, tryFormats = c(
    "%Y-%m-%d", "%m/%d/%Y", "%d/%m/%Y", "%Y/%m/%d", "%m-%d-%Y"
  )))
}

sav <- sav |>
  mutate(date = parse_dates(date_raw), year = year(date)) |>
  select(-date_raw)

# --- 5. Harmonize the cover metric -----------------------------------------
# Braun-Blanquet classes -> approximate percent-cover midpoints.
# Pre-2022 exports use classes; 2022+ exports use true percent cover.

bb_to_percent <- c(
  "+" = 0.5,
  "r" = 0.5,
  "1" = 5,
  "2" = 17.5,
  "3" = 37.5,
  "4" = 62.5,
  "5" = 87.5
)

sav <- sav |>
  mutate(
    cover_numeric = case_when(
      !is.na(cover_pc)                              ~ cover_pc,
      !is.na(cover_bb) & cover_bb %in% names(bb_to_percent) ~
        unname(bb_to_percent[cover_bb]),
      TRUE                                          ~ NA_real_
    ),
    cover_method = case_when(
      !is.na(cover_pc) ~ "percent",
      !is.na(cover_bb) ~ "braun_blanquet",
      TRUE             ~ NA_character_
    )
  ) |>
  filter(!is.na(site), !is.na(cover_numeric), !is.na(date))

if (nrow(sav) == 0) {
  stop("No rows survived cleaning. Check the COLUMN MAPPING block.")
}

message(
  "Rows retained: ", nrow(sav),
  " | sites: ", n_distinct(sav$site),
  " | species: ", n_distinct(sav$species),
  " | years: ", paste(range(sav$year, na.rm = TRUE), collapse = "-")
)

# --- 6. Output 1: species-level table (for RDA) ----------------------------

sav_species <- sav |>
  select(site, latitude, longitude, date, year, species,
         cover_method, cover_numeric,
         temperature, salinity, dissolved_oxygen, ph)

write_csv(sav_species, here("data", "processed", "seagrass_species.csv"))
message("Wrote data/processed/seagrass_species.csv (", nrow(sav_species), " rows)")

# --- 7. Output 2: total cover per site x date (for GAMs) -------------------

sav_total <- sav |>
  group_by(site, latitude, longitude, date, year) |>
  summarise(
    total_cover      = mean(cover_numeric, na.rm = TRUE),
    temperature      = mean(temperature,      na.rm = TRUE),
    salinity         = mean(salinity,         na.rm = TRUE),
    dissolved_oxygen = mean(dissolved_oxygen, na.rm = TRUE),
    ph               = mean(ph,               na.rm = TRUE),
    .groups = "drop"
  ) |>
  mutate(across(c(temperature, salinity, dissolved_oxygen, ph),
                ~ ifelse(is.nan(.x), NA_real_, .x)))

write_csv(sav_total, here("data", "processed", "seagrass_total.csv"))
message("Wrote data/processed/seagrass_total.csv (", nrow(sav_total), " rows)")

# --- 8. Sanity checks ------------------------------------------------------

message("\n--- Sanity checks ---")
message("Cover range: ",
        paste(round(range(sav$cover_numeric, na.rm = TRUE), 1), collapse = " - "))
message("Zero-cover rows: ", sum(sav$cover_numeric == 0, na.rm = TRUE))
message("NA temperature: ", sum(is.na(sav_total$temperature)),
        " / ", nrow(sav_total))
message("NA salinity:    ", sum(is.na(sav_total$salinity)),
        " / ", nrow(sav_total))
message("\nNext: run R/03_clean_environment.R")
