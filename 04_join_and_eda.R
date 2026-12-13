# R/04_join_and_eda.R
# ---------------------------------------------------------------------------
# Spatially and temporally join seagrass observations to environmental
# measurements, then run exploratory diagnostics on the merged table.
#
# Input:  data/processed/seagrass_total.csv     (from 02_clean_seagrass.R)
#         data/processed/environment_clean.csv  (from 03_clean_environment.R)
# Output: data/processed/seagrass_env.csv
#         output/figures/eda_scatter.png
#
# Matching rule: for each seagrass observation (site x date), find the
# nearest environmental observation within +/- `match_window` days. In-situ
# temperature and salinity from the seagrass survey itself are preferred;
# the matched environmental value is used only where in-situ is missing.
# ---------------------------------------------------------------------------

library(tidyverse)
library(sf)
library(here)
library(fs)

dir_create(here("output", "figures"))

# --- 1. Read inputs --------------------------------------------------------

seagrass <- read_csv(here("data", "processed", "seagrass_total.csv"),
                     show_col_types = FALSE)
env      <- read_csv(here("data", "processed", "environment_clean.csv"),
                     show_col_types = FALSE)

message("Seagrass rows: ", nrow(seagrass))
message("Environment rows: ", nrow(env))

if (nrow(seagrass) == 0) stop("Seagrass table is empty. Check R/02.")
if (nrow(env)      == 0) stop("Environment table is empty. Check R/03.")

# --- 2. Convert both to sf -------------------------------------------------

seagrass_sf <- seagrass |>
  filter(!is.na(latitude), !is.na(longitude), !is.na(date)) |>
  st_as_sf(coords = c("longitude", "latitude"), crs = 4326, remove = FALSE)

env_sf <- env |>
  filter(!is.na(latitude), !is.na(longitude), !is.na(date)) |>
  st_as_sf(coords = c("longitude", "latitude"), crs = 4326, remove = FALSE)

# Restrict environmental data to roughly the seagrass year range; this
# speeds up the per-observation search substantially when the environmental
# file spans decades the seagrass data do not cover.
sg_years <- range(seagrass_sf$year, na.rm = TRUE)
env_sf   <- env_sf |>
  filter(year >= sg_years[1] - 1, year <= sg_years[2] + 1)

message("Env rows within seagrass year range (",
        paste(sg_years, collapse = "-"), "): ", nrow(env_sf))

# --- 3. Matching function --------------------------------------------------

match_window <- 90  # days

nearest_in_window <- function(sg_i, env_sf, window = 90) {
  cand <- env_sf |>
    filter(abs(as.numeric(date - sg_i$date)) <= window)

  empty <- tibble(
    env_station       = NA_character_,
    env_date          = as.Date(NA),
    days_apart        = NA_real_,
    dist_km           = NA_real_,
    env_temperature   = NA_real_,
    env_salinity      = NA_real_,
    env_chlorophyll_a = NA_real_,
    env_din           = NA_real_,
    env_srp           = NA_real_,
    env_tss           = NA_real_
  )

  if (nrow(cand) == 0) return(empty)

  j       <- st_nearest_feature(sg_i, cand)
  hit     <- cand[j, ]
  dist_km <- as.numeric(st_distance(sg_i, hit)) / 1000

  tibble(
    env_station       = hit$station,
    env_date          = hit$date,
    days_apart        = abs(as.numeric(hit$date - sg_i$date)),
    dist_km           = dist_km,
    env_temperature   = hit$temperature,
    env_salinity      = hit$salinity,
    env_chlorophyll_a = hit$chlorophyll_a,
    env_din           = hit$din,
    env_srp           = hit$srp,
    env_tss           = hit$total_suspended_solids
  )
}

# --- 4. Run the match ------------------------------------------------------
# Note: this is a per-row loop. For a few hundred seagrass observations it
# takes seconds; for tens of thousands, consider a spatial index or
# data.table-based distance join.

message("Matching ", nrow(seagrass_sf), " seagrass observations to env stations...")

matched <- map_dfr(
  seq_len(nrow(seagrass_sf)),
  ~ nearest_in_window(seagrass_sf[.x, ], env_sf, window = match_window)
)

seagrass_matched <- bind_cols(
  seagrass_sf |> st_drop_geometry(),
  matched
)

# --- 5. Coalesce in-situ vs matched environmental values -------------------

seagrass_env <- seagrass_matched |>
  mutate(
    temperature = coalesce(temperature, env_temperature),
    salinity    = coalesce(salinity,    env_salinity),
    turbidity   = env_tss,              # TSS as turbidity proxy
    chla        = env_chlorophyll_a,
    din         = env_din,
    srp         = env_srp
  ) |>
  select(
    site, latitude, longitude, date, year, total_cover,
    temperature, salinity, turbidity, chla, din, srp,
    env_station, days_apart, dist_km
  ) |>
  mutate(across(c(temperature, salinity, turbidity, chla, din, srp),
                ~ ifelse(is.nan(.x), NA_real_, .x)))

# --- 6. Write output ------------------------------------------------------

write_csv(seagrass_env, here("data", "processed", "seagrass_env.csv"))
message("Wrote data/processed/seagrass_env.csv (", nrow(seagrass_env), " rows)")

# --- 7. Matching quality report -------------------------------------------

message("\n--- Matching quality ---")
message("Rows written:               ", nrow(seagrass_env))
message("Rows with no env match:     ", sum(is.na(seagrass_env$env_station)))
message("Median distance to station: ",
        round(median(seagrass_env$dist_km,   na.rm = TRUE), 1), " km")
message("Median days apart:          ",
        round(median(seagrass_env$days_apart, na.rm = TRUE), 1), " days")

# If the median distance is large (>20 km) or most rows are unmatched, the
# join is too loose or the coordinate systems disagree. Investigate before
# proceeding.

message("\nCoverage of environmental predictors (%):")
coverage <- seagrass_env |>
  summarise(across(
    c(temperature, salinity, turbidity, chla, din, srp),
    ~ round(100 * mean(!is.na(.x)), 1)
  ))
print(coverage)

# --- 8. Collinearity ------------------------------------------------------

message("\n--- Predictor correlations (Pearson) ---")
pred_cor <- seagrass_env |>
  select(temperature, salinity, turbidity, chla, din, srp) |>
  cor(use = "pairwise.complete.obs")
print(round(pred_cor, 2))

high_cor <- which(abs(pred_cor) > 0.7 & upper.tri(pred_cor), arr.ind = TRUE)
if (nrow(high_cor) > 0) {
  message("Predictor pairs with |r| > 0.7 (consider dropping or combining one):")
  for (i in seq_len(nrow(high_cor))) {
    message("  ", rownames(pred_cor)[high_cor[i, 1]],
            " vs ", colnames(pred_cor)[high_cor[i, 2]],
            " (r = ", round(pred_cor[high_cor[i, 1], high_cor[i, 2]], 2), ")")
  }
}

# --- 9. Zero-inflation -----------------------------------------------------

pct_zero <- mean(seagrass_env$total_cover == 0, na.rm = TRUE) * 100
message("\n--- Zero-inflation ---")
message("Rows with zero cover: ", round(pct_zero, 1), "%")
if (pct_zero > 25) {
  message("Note: >25% zeros. A beta or hurdle model may fit better than OLS.")
}

# --- 10. Quick EDA scatter -------------------------------------------------

eda_long <- seagrass_env |>
  pivot_longer(
    cols = c(temperature, salinity, turbidity, chla, din, srp),
    names_to = "predictor", values_to = "value"
  ) |>
  filter(!is.na(value), !is.na(total_cover))

p <- ggplot(eda_long, aes(x = value, y = total_cover)) +
  geom_point(alpha = 0.3, size = 0.8) +
  geom_smooth(method = "loess", se = TRUE, colour = "firebrick") +
  facet_wrap(~ predictor, scales = "free_x") +
  labs(x = NULL, y = "Total seagrass cover (%)") +
  theme_minimal()

ggsave(here("output", "figures", "eda_scatter.png"),
       p, width = 9, height = 6, dpi = 200)

message("\nWrote output/figures/eda_scatter.png")
message("\nNext: run R/05_models_and_figures.R")
