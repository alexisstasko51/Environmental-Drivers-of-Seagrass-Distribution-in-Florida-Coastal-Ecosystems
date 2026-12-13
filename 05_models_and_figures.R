# R/05_models_and_figures.R
# ---------------------------------------------------------------------------
# Multivariate ordination (RDA) and non-linear regression (GAM) of seagrass
# abundance against environmental predictors, plus publication-quality
# figures.
#
# Input:  data/processed/seagrass_env.csv      (from 04_join_and_eda.R)
#         data/processed/seagrass_species.csv  (from 02_clean_seagrass.R)
# Output: output/figures/rda_biplot.png
#         output/figures/gam_partial_effects.png
#         output/figures/gam_diagnostics.png
#         output/figures/variable_importance.png
#         output/gam_summary.txt
#         output/gam_smooth_terms.csv
# ---------------------------------------------------------------------------

library(tidyverse)
library(vegan)
library(mgcv)
library(here)
library(fs)

dir_create(here("output", "figures"))

# --- 1. Read inputs --------------------------------------------------------

seagrass_env <- read_csv(here("data", "processed", "seagrass_env.csv"),
                         show_col_types = FALSE)
seagrass_sp  <- read_csv(here("data", "processed", "seagrass_species.csv"),
                         show_col_types = FALSE)

message("seagrass_env rows:     ", nrow(seagrass_env))
message("seagrass_species rows: ", nrow(seagrass_sp))

# ===========================================================================
#  PART A. REDUNDANCY ANALYSIS (community composition ~ environment)
# ===========================================================================

message("\n=== RDA: species composition ~ environment ===\n")

# --- 2. Build site x species community matrix ------------------------------

comm_long <- seagrass_sp |>
  group_by(site, species) |>
  summarise(cover = mean(cover_numeric, na.rm = TRUE), .groups = "drop")

comm <- comm_long |>
  pivot_wider(names_from = species, values_from = cover, values_fill = 0) |>
  column_to_rownames("site")

# --- 3. Build site-level environmental matrix -----------------------------

env_rda <- seagrass_env |>
  group_by(site) |>
  summarise(
    temperature = mean(temperature, na.rm = TRUE),
    salinity    = mean(salinity,    na.rm = TRUE),
    turbidity   = mean(turbidity,   na.rm = TRUE),
    chla        = mean(chla,        na.rm = TRUE),
    din         = mean(din,         na.rm = TRUE),
    srp         = mean(srp,         na.rm = TRUE),
    .groups = "drop"
  ) |>
  column_to_rownames("site")

# --- 4. Match sites, drop incomplete rows, Hellinger-transform community ---

common_sites <- intersect(rownames(comm), rownames(env_rda))
message("Sites with both community and environment data: ", length(common_sites))

if (length(common_sites) < 5) {
  warning("Fewer than 5 common sites. Skipping RDA.")
  rda_mod <- NULL
} else {
  comm    <- comm[common_sites, , drop = FALSE]
  env_rda <- env_rda[common_sites, , drop = FALSE]

  complete <- complete.cases(env_rda) & rowSums(comm) > 0
  comm     <- comm[complete, , drop = FALSE]
  env_rda  <- env_rda[complete, , drop = FALSE]
  message("Sites after complete-case filter: ", nrow(comm))

  if (nrow(comm) < 5) {
    warning("Too few complete sites for RDA. Skipping.")
    rda_mod <- NULL
  } else {
    comm_hel <- decostand(comm, method = "hellinger")
    env_std  <- as.data.frame(scale(env_rda))

    rda_mod <- rda(comm_hel ~ ., data = env_std)

    # Significance tests
    message("\nGlobal RDA test:")
    print(anova(rda_mod, permutations = 999))

    message("\nPer-term RDA tests:")
    print(anova(rda_mod, permutations = 999, by = "term"))

    message("\nVariance inflation factors (values > 10 indicate collinearity):")
    print(round(vif.cca(rda_mod), 2))

    # --- 5. RDA biplot ----------------------------------------------------
    png(here("output", "figures", "rda_biplot.png"),
        width = 2000, height = 1600, res = 300)
    plot(rda_mod,
         scaling = 2,
         type = "text",
         main = "RDA: seagrass community ~ environment",
         cex = 0.8)
    dev.off()
    message("\nWrote output/figures/rda_biplot.png")

    # Eigenvalue summary
    eig <- rda_mod$CCA$eig / sum(rda_mod$CCA$eig) * 100
    message("\nVariance explained by RDA axes (%):")
    print(round(head(eig, 5), 1))
  }
}

# ===========================================================================
#  PART B. GENERALIZED ADDITIVE MODEL (total cover ~ environment)
# ===========================================================================

message("\n=== GAM: total cover ~ environment ===\n")

# --- 6. Prepare GAM data ---------------------------------------------------

gam_data <- seagrass_env |>
  filter(!is.na(total_cover), total_cover >= 0, total_cover <= 100) |>
  mutate(total_cover = pmin(pmax(total_cover, 0), 100))

message("GAM input rows: ", nrow(gam_data))
message("Rows with zero cover: ", sum(gam_data$total_cover == 0),
        " (", round(100 * mean(gam_data$total_cover == 0), 1), "%)")

# Smithson & Verkuilen (2006) transformation of [0,1] proportions to (0,1)
# required by the beta family.
n_obs <- nrow(gam_data)
gam_data <- gam_data |>
  mutate(
    cover_prop = total_cover / 100,
    cover_adj  = (cover_prop * (n_obs - 1) + 0.5) / n_obs
  )

if (nrow(gam_data) < 30) {
  stop("Fewer than 30 rows for GAM. Cannot fit a reliable model.")
}

# --- 7. Fit the GAM --------------------------------------------------------

gam_formula <- cover_adj ~
  s(temperature, k = 5) +
  s(salinity,    k = 5) +
  s(turbidity,   k = 5) +
  s(din,         k = 5) +
  s(srp,         k = 5) +
  s(site, bs = "re")

gam_mod <- tryCatch(
  gam(gam_formula, data = gam_data, family = betar(link = "logit"),
      method = "REML", na.action = na.omit),
  error = function(e) {
    message("betar GAM failed (", conditionMessage(e), ").")
    message("Falling back to gaussian GAM on logit-transformed cover.")
    gam_data <- gam_data |>
      mutate(cover_adj = qlogis(cover_adj))
    gam(gam_formula, data = gam_data, family = gaussian(),
        method = "REML", na.action = na.omit)
  }
)

# Save summary
sink(here("output", "gam_summary.txt"))
cat("GAM summary — cover ~ s(temperature) + s(salinity) + s(turbidity) +",
    "s(din) + s(srp) + s(site, re)\n\n")
print(summary(gam_mod))
sink()
message("Wrote output/gam_summary.txt")

print(summary(gam_mod))
message("\nRows used in GAM after na.omit: ", nobs(gam_mod))

# --- 8. Diagnostics --------------------------------------------------------

png(here("output", "figures", "gam_diagnostics.png"),
    width = 2000, height = 2000, res = 200)
par(mfrow = c(2, 2))
gam.check(gam_mod)
dev.off()
message("Wrote output/figures/gam_diagnostics.png")

# --- 9. Partial effects plot ----------------------------------------------

png(here("output", "figures", "gam_partial_effects.png"),
    width = 2400, height = 2000, res = 200)
par(mfrow = c(2, 3), mar = c(4, 4, 2, 1))
plot(gam_mod, pages = 1, shade = TRUE, rug = TRUE,
     scale = 0, seWithMean = TRUE)
dev.off()
message("Wrote output/figures/gam_partial_effects.png")

# --- 10. Variable importance table ----------------------------------------

sm <- summary(gam_mod)$s.table

smooth_table <- tibble(
  term       = rownames(sm),
  edf        = sm[, "edf"],
  ref_df     = sm[, "Ref.df"],
  F          = sm[, "F"],
  p          = sm[, "p-value"],
  importance = edf * F
) |>
  arrange(p)

print(smooth_table)
write_csv(smooth_table, here("output", "gam_smooth_terms.csv"))
message("Wrote output/gam_smooth_terms.csv")

# --- 11. Variable importance figure ---------------------------------------

plot_df <- smooth_table |>
  filter(!grepl("site", term)) |>
  mutate(
    term = str_remove_all(term, "s\\(|\\)"),
    term = factor(term, levels = term[order(importance)])
  )

p_imp <- ggplot(plot_df, aes(x = term, y = importance, fill = p < 0.05)) +
  geom_col(show.legend = TRUE) +
  coord_flip() +
  scale_fill_manual(
    values = c(`TRUE` = "steelblue", `FALSE` = "grey70"),
    labels = c(`TRUE` = "p < 0.05", `FALSE` = "p >= 0.05"),
    name   = NULL
  ) +
  labs(
    x       = NULL,
    y       = "Relative importance (edf x F)",
    title   = "Variable importance in the seagrass cover GAM",
    caption = "Importance = effective degrees of freedom x F-statistic"
  ) +
  theme_minimal(base_size = 12)

ggsave(here("output", "figures", "variable_importance.png"),
       p_imp, width = 7, height = 4.5, dpi = 300)
message("Wrote output/figures/variable_importance.png")

# --- 12. Session info for reproducibility --------------------------------

writeLines(
  capture.output(sessionInfo()),
  here("output", "session_info.txt")
)
message("\nWrote output/session_info.txt")
message("\nAll done.")
