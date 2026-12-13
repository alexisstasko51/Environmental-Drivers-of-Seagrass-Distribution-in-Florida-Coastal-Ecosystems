# R/01_download.R
# ---------------------------------------------------------------------------
# Project setup: Environmental Drivers of Seagrass Distribution in Florida
# Coastal Ecosystems
#
# This script does NOT download data automatically. Both SEACAR data products
# are distributed behind a data-use notice that must be accepted in a browser,
# so the download is a manual step. This script:
#   1. Creates the folder structure the pipeline expects.
#   2. Documents exactly which files to download and where to put them.
#
# Run this once, at the start of the project. Re-running it is safe.
# ---------------------------------------------------------------------------

library(here)
library(fs)

# --- 1. Create the folder structure ----------------------------------------

dir_create(here("data", "raw", "seacar_560"))
dir_create(here("data", "raw", "seacar_3"))
dir_create(here("data", "processed"))
dir_create(here("output", "figures"))

message("Folder structure ready.")

# --- 2. Seagrass abundance (SEACAR Program 560) ----------------------------
#
# Go to:  https://data.florida-seacar.org/programs/details/560
#
#   1. Accept the data-use notice.
#   2. Download the seagrass (SAV) data export. It is usually an .xlsx file,
#      e.g. BBSAP_Program560_SAVdata_2022_AllSystems.xlsx
#   3. Save it into:  data/raw/seacar_560/
#
# This file contains percent cover by species, plus in-situ temperature,
# salinity, dissolved oxygen, and pH recorded at each seagrass sampling site.
#
# IMPORTANT: column names in the SEACAR export may not match the placeholders
# in R/02_clean_seagrass.R. After downloading, open the file and inspect the
# column names before running the cleaning script:
#
#   library(readxl)
#   excel_sheets("data/raw/seacar_560/<your-file>.xlsx")
#   sav <- read_excel("data/raw/seacar_560/<your-file>.xlsx", sheet = 1)
#   names(sav)
#   glimpse(sav)
#
# Then update the select()/mutate() calls in 02_clean_seagrass.R to match.

# --- 3. Water chemistry (SEACAR Program 3) ---------------------------------
#
# Go to:  https://data.florida-seacar.org/programs/details/3
#
#   1. Accept the data-use notice.
#   2. Download the NOAA AOML South Florida Program water-chemistry export.
#   3. Save it into:  data/raw/seacar_3/
#
# Variables include temperature, salinity, chlorophyll a, ammonium,
# nitrate+nitrite, soluble reactive phosphate, and total suspended solids.
#
# Same caveat: inspect names() on the downloaded file and update the
# column mappings in R/03_clean_environment.R to match.

# --- 4. Optional: continuous mooring data (NOAA NCEI) ----------------------
#
# If you want high-frequency temperature and salinity for antecedent-window
# summaries (e.g., mean temperature in the 30 days before a seagrass survey),
# download NetCDF files from NOAA NCEI for a nearby mooring, for example:
#
#   USF-COMPS-ARP:
#   https://www.ncei.noaa.gov/access/metadata/landing-page/bin/iso?id=gov.noaa.nodc:0306424
#
# Save the .nc files into:  data/raw/ncei_comps/
# This step is optional and not required for the core pipeline.

# --- 5. Confirm everything is in place -------------------------------------

raw_560 <- dir_ls(here("data", "raw", "seacar_560"), recurse = TRUE)
raw_3   <- dir_ls(here("data", "raw", "seacar_3"),   recurse = TRUE)

if (length(raw_560) == 0) {
  message("  [ ] No seagrass file yet in data/raw/seacar_560/")
} else {
  message("  [x] Seagrass file(s) found: ", length(raw_560))
}

if (length(raw_3) == 0) {
  message("  [ ] No water-chemistry file yet in data/raw/seacar_3/")
} else {
  message("  [x] Water-chemistry file(s) found: ", length(raw_3))
}

message("\nWhen both boxes are [x], run R/02_clean_seagrass.R next.")
