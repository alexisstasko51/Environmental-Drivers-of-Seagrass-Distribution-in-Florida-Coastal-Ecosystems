# R/02_clean_seagrass.R

library(tidyverse)
library(here)
library(readxl)
library(janitor)
library(fs)

# ---- 0. Locate the raw file -----------------------------------------------

raw_dir <- here("data", "raw", "seacar_560")
raw_files <- dir_ls(raw_dir, regexp = "\\.(xlsx|xls|csv)$")

if (length(raw_files) == 0) {
  stop("No data file found in ", raw_dir,
       ". Run R/01_download.R and follow its instructions.")
}
if (length(raw_files) > 1) {
  warning("Multiple files found; using the first: ", raw_files[1])
}
raw_path <- raw_files[1]
message("Reading: ", raw_path)

# ---- 1. Read --------------------------------------------------------------

if (grepl("\\.csv$", raw_path)) {
  sav_raw <- read_csv(raw_path, show_col_types = FALSE) |> clean_names()
} else {
  sheets <- excel_sheets(raw_path)
  message("Sheets found: ", paste(sheets, collapse = ", "))
  # adjust sheet index/name here if the SAV data is not on the first sheet
  sav_raw <- read_excel(raw_path, sheet = 1) |> clean_names()
}

message("Columns in raw file:")
print(names(sav_raw))
