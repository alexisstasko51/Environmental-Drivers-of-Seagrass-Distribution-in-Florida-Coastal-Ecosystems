# Environmental Drivers of Seagrass Distribution in Florida Coastal Ecosystems

**How do water temperature, salinity, turbidity, and nutrient concentrations influence seagrass distribution and abundance in Florida coastal ecosystems?**

A reproducible R analysis combining publicly available Florida seagrass monitoring data with coincident water-quality measurements, using multivariate ordination and non-linear regression to identify which environmental variables are most strongly associated with seagrass cover and community composition.

<!-- Replace with the URL of the rendered report once it is published -->
**📄 Rendered report:** [seagrass_analysis.html](report/seagrass_analysis.html)

---

## Table of contents

- [Research question](#research-question)
- [Data sources](#data-sources)
- [Analysis approach](#analysis-approach)
- [R skills demonstrated](#r-skills-demonstrated)
- [Repository structure](#repository-structure)
- [Reproducing the analysis](#reproducing-the-analysis)
- [Key findings](#key-findings)
- [Limitations](#limitations)
- [License](#license)
- [Author](#author)

---

## Research question

Seagrasses are foundation species in shallow coastal waters, but their distribution and abundance are sensitive to water temperature, salinity, light availability (mediated by turbidity and chlorophyll), and nutrient concentrations. In Florida, seagrass monitoring programs have collected abundance data for decades, and coincident water-quality measurements now make it possible to ask, quantitatively, which environmental variables matter most.

This project asks:

> **How do water temperature, salinity, turbidity, and dissolved inorganic nutrients influence seagrass distribution and abundance in the Big Bend Seagrasses Aquatic Preserve, Florida?**

The analysis uses two complementary approaches:

1. **Community-level:** redundancy analysis (RDA) relating the full species × site cover matrix to the environmental predictor matrix.
2. **Abundance-level:** generalized additive models (GAMs) relating total seagrass cover to smooth functions of each environmental predictor.

---

## Data sources

| Dataset | Variables | Source |
|---|---|---|
| **Seagrass abundance** (SEACAR Program 560) | Percent cover by species; in-situ temperature, salinity, DO, pH at each sampling site | [Florida SEACAR Data Discovery Interface — Program 560](https://data.florida-seacar.org/programs/details/560) |
| **Water chemistry** (SEACAR Program 3) | Temperature, salinity, chlorophyll *a*, ammonium, nitrate+nitrite, soluble reactive phosphate, total suspended solids | [Florida SEACAR Data Discovery Interface — Program 3](https://data.florida-seacar.org/programs/details/3) |

Raw data are **not committed** to this repository. See [`R/01_download.R`](R/01_download.R) for the download procedure. Both sources are publicly available under their respective agency terms of use (Florida Fish and Wildlife Conservation Commission; NOAA).

---

## Analysis approach

The workflow is split into sequential scripts so that each stage can be inspected, rerun, and verified independently.

| Stage | Script | What it does |
|---|---|---|
| 1. Download | `R/01_download.R` | Creates the `data/raw/` folder structure and documents the SEACAR download URLs |
| 2. Clean seagrass data | `R/02_clean_seagrass.R` | Standardizes cover metrics across the 2022 Braun-Blanquet → percent-cover transition; builds a site × species matrix and a site × date total-cover table |
| 3. Clean environment data | `R/03_clean_environment.R` | Harmonizes units; computes dissolved inorganic nitrogen (DIN) and SRP; optionally derives antecedent-window summaries from NCEI moorings |
| 4. Join and EDA | `R/04_join_and_eda.R` | Spatially matches each seagrass site to the nearest environmental station within a 90-day window; checks collinearity and zero-inflation |
| 5. Models and figures | `R/05_models_and_figures.R` | Runs the RDA and GAM, extracts smooth-term significance, writes figures to `output/figures/` |

The final report is a Quarto document that reproduces every figure, table, and claim in this README:

- `report/seagrass_analysis.qmd` — source
- `report/references.bib` — bibliography

---

## R skills demonstrated

| Skill | Package | Where it is used |
|---|---|---|
| Data cleaning | `tidyverse` | `02_clean_seagrass.R`, `03_clean_environment.R` |
| Visualization | `ggplot2`, `patchwork` | EDA and report figures |
| Statistical modeling | `stats`, `mgcv` | Beta-family GAMs with site random effect |
| Ecological analysis | `vegan` | RDA, Hellinger transformation, `anova.cca`, `vif.cca` |
| Spatial analysis | `sf` | Nearest-station join, coordinate handling |
| Reporting | `quarto` | Reproducible HTML and PDF report |

---

## Repository structure

```
seagrass-florida/
├── README.md
├── LICENSE
├── .gitignore
├── seagrass-florida.Rproj
├── _quarto.yml
├── R/
│   ├── 01_download.R
│   ├── 02_clean_seagrass.R
│   ├── 03_clean_environment.R
│   ├── 04_join_and_eda.R
│   └── 05_models_and_figures.R
├── data/
│   ├── raw/            # not committed; populated by R/01_download.R
│   └── processed/      # cleaned CSVs used by the models
├── report/
│   ├── seagrass_analysis.qmd
│   └── references.bib
└── output/
    └── figures/        # RDA biplot, GAM partial effects, EDA figures
```

---

## Reproducing the analysis

### Requirements

- R ≥ 4.3
- Quarto ≥ 1.4
- The packages declared in `renv.lock` (or install manually: `tidyverse`, `sf`, `vegan`, `mgcv`, `patchwork`, `corrplot`, `janitor`, `readxl`, `here`, `knitr`)

### Steps

```r
# 1. Clone the repository
git clone https://github.com/<your-username>/seagrass-florida.git
cd seagrass-florida

# 2. Restore the R environment
# install.packages("renv")
renv::restore()

# 3. Download the raw data
source("R/01_download.R")
# Follow the printed instructions to place the downloaded SEACAR files
# in data/raw/seacar_560/ and data/raw/seacar_3/

# 4. Run the pipeline in order
source("R/02_clean_seagrass.R")
source("R/03_clean_environment.R")
source("R/04_join_and_eda.R")
source("R/05_models_and_figures.R")

# 5. Render the report
quarto::quarto_render("report/seagrass_analysis.qmd")
```

The rendered report will be written to `output/seagrass_analysis.html`.

---

## Key findings

<!-- Fill in after running the pipeline. Keep to 3–5 sentences. -->

- **Variable importance.** *(e.g., Salinity and temperature showed the strongest and most non-linear associations with total seagrass cover; turbidity was negatively associated at high values; DIN and SRP had weaker and less consistent effects.)*
- **Community composition.** *(e.g., The first RDA axis explained XX% of constrained community variation and was dominated by a salinity gradient; the second axis separated sites by turbidity.)*
- **Non-linearities.** *(e.g., GAM partial effects indicated a temperature optimum near XX °C and a salinity threshold below which cover declined sharply.)*

Figures referenced above are in [`output/figures/`](output/figures/).

---

## Limitations

- **Temporal mismatch.** Seagrass quadrat sampling is annual and site-based, while shipboard water-quality surveys are episodic. Environmental variables are matched using a 90-day nearest-station window, which introduces residual mismatch.
- **Spatial mismatch.** Seagrass and water-quality stations are not co-located; nearest-station matching can introduce small spatial errors in predictor values.
- **Cover-metric harmonization.** The 2022 transition from Braun-Blanquet classes to true percent cover required conversion to a common scale. Pre-2022 absolute cover values are therefore approximate.
- **Turbidity proxy.** Turbidity is represented by total suspended solids rather than direct nephelometric turbidity measurements.
- **Unmeasured drivers.** Light attenuation (from the diffuse attenuation coefficient, *K_d*), epiphyte loads, sediment type, and herbivory are not included and could confound the environmental signal.

---

## License

Code is released under the [MIT License](LICENSE). The SEACAR and NOAA data are subject to their respective agency terms of use and are not redistributed in this repository.

---

## Author

**Alexis Stasko**  
<alexisstasko51@gmail.com>

If you use or adapt this workflow, a citation or link back to this repository is appreciated.
