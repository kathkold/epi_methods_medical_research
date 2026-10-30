# Synthetic Danish Child Health Register — PhD course

**Course:** Epidemiological Methods in Medical Research  
**Language:** R (`data.table`), reproducible targets pipeline  
**Snapshot:** default 31 December 2025  
**Status:** synthetic teaching data; not actual Danish CPR records

## Start here

Place these files in one project directory, preserving the `reference/` folder.

```r
install.packages(c("data.table", "targets"))
source("simulate_child_register.R")

# Optional: manually generate a small linked cohort (see example_run.R).
source("example_run.R")

# For the full, reproducible pipeline instead:
targets::tar_make()
targets::tar_read(validation)
```

The file `_targets.R` is ready to use (not just an example); it creates all public datasets as **CSV and RDS** files under `data/students/`. Instructor-only growth factors, measurement errors and survey nonselection information are written to `data/instructor/`. The `_targets_example.R` file is an identical convenience copy. The included `example_run.R` and `tests/test_first_event_reconciliation.R` also use the corrected first-event logic.

**Requirements:** R >= 4.1, `data.table` for generation, and `targets` for the optional pipeline. Run from the project root. No online API calls are needed during the simulation.

## One function per dataset

Every simulator below takes `sample_size` and `administrative_censoring`; downstream functions **also take the same `population` dataset**. Setting `sample_size` for each function does NOT generate a new unrelated sample. It is checked against `nrow(population)`.

| Function | Result | Key parameters |
|---|---|---|
| `simulate_population()` | One row/person with fictional `cpr`, date of birth, sex, municipality, region | `birth_years`, `seed` |
| `simulate_latent_traits()` | Instructor-only shared growth/adult-process effects (helper) | `population`, `seed` |
| `simulate_emigrations()` | Provisional `cpr`, `emigration_date` candidates | `population`, `event_rates_file` |
| `finalize_emigrations()` | Final first-emigration dataset; removes emigrations after an observed earlier domestic death | Candidate emigrations, observed deaths |
| `simulate_deaths()` | `cpr`, `death_date`; domestic deaths before candidate emigration | `population`, `emigrations = emigration_candidates`, `event_rates_file` |
| `simulate_child_measurements()` | Long measurements (one row per encounter; duplicates deliberately injected) | `population`, `latent_traits`, `deaths`, `emigrations`, `iotf_reference_file`, error rates |
| `simulate_smoking()` | One record per reported child, household passive smoking | `population`, vital events |
| `simulate_breastfeeding()` | One record per reported infant; stop date/days | `population`, vital events |
| `simulate_adult_weight()` | Cross-sectional age-25 survey among children with prior measurements | `survey_date`, `selected`, `reason_not_selected`, `selection_strength` |

Most functions additionally accept `seed` so each target is reproducible without depending on call order. Public register generators return **data.tables**, not a single monolithic list. For the two teaching audits, pass `return_details=TRUE` to the measurement/adult functions; those return a list with `observed` and a teacher-only audit.

## Age-25 survey (important)

The adult survey uses one fixed `survey_date` (default **2025-06-30**) and includes **only people who**:

1. are approximately age 25 at the survey date (default 24.5–25.5 years);
2. have **at least one observed childhood measurement** in the synthetic register;
3. have not died or permanently emigrated by the survey date.

The number selected is **exactly** `round(selected * number_eligible)`, e.g. 80% with `selected=.80`. Selection is *not* random if the `reason_not_selected` formula includes predictors:

```r
simulate_adult_weight(
  sample_size = nrow(population), population = population,
  latent_traits = latent_traits, child_measurements = child_measurements,
  emigrations = emigrations, deaths = deaths,
  administrative_censoring = as.Date("2025-12-31"),
  survey_date = as.Date("2025-06-30"),
  selected = 0.80,
  reason_not_selected = ~ I(bmi < 25) + I(sex == "M") +
                          I(healthcare_need == 0),
  selection_strength = 1
)
```

**Formula interpretation:** variables/transforms in the one-sided formula define nonselection propensity. After standardized model-matrix columns are combined, **larger values mean lower selection weights**. For example, `~ I(bmi < 25)` makes those with BMI below 25 relatively less likely to be selected. Use `~ 1` or `selection_strength=0` for simple random sampling. The formula controls *who* is omitted; `selected` separately sets the *number* omitted. Available predictors in the formula include `bmi` (latent adult BMI before selection), `sex`, `healthcare_need`, `adolescent_bmi`, and `age_at_survey` (plus other latent columns if desired). This is **teaching syntax**, not a fitted propensity model. `healthcare_need` and adult BMI before selection are not included in student exports.

The underlying adult BMI combines a persistent adiposity component from childhood, age-related changes, an unobserved adult lifestyle factor and an individual-specific random adult change (SD about 2.1 kg/m²). Thus a regression of adult BMI on adolescent BMI will have a genuine association but substantial unexplained variation. Neither causal identification nor measurement error correction is implied.

## Childhood growth and measurements

Growth paths use sex-specific *illustrative* height/BMI mean curves plus persistent child-specific size and adiposity deviations. A warped age scale creates differences in pubertal timing without needing to fit a complex nonlinear mixed model. The BMI reference has an infancy maximum, a school-entry minimum (adiposity rebound), and adolescent increase. These mechanisms were informed by the infancy-childhood-puberty model of Karlberg (1989), SITAR (Cole et al. 2010), and literature on BMI rebound. They are **not Danish/WHO normative growth curves**.

Childhood height is in **centimeters** (rounded to the nearest 0.5 cm), weight in **grams**; IOTF BMI categories start at age 2. The included `reference/iotf_cutoffs.csv` contains half-year age/sex cutoffs, linearly interpolated to continuous ages. Categories use **teaching codes** 1–4; they are not represented as the exact published Danish register's numeric codes. The reference LMS coefficients and cutoff derivation are detailed in the earlier version of this package and sourced below.

Visit opportunities are concentrated in infancy, followed by GP/health-nurse visits at ages 1–5 and school health checks around ages 6, 9–10 and 14–16. Actual observed visits are irregular; missingness varies with calendar year (especially 2009–2011 and the post-2017 period), municipality and some simulated traits. Deliberate errors include digit errors, erroneously copied height/weight, missing items, category discordance and duplicates. No date of an anthropometric measurement is deliberately made invalid.

## Smoking and breastfeeding match the *historical* article

- `simulate_smoking()`: `PASSIVRYGNINGKODE` is **0 = exposed**, **1 = not exposed**, **2 = unknown** (unusual direction but faithfully follows Andersen et al. 2023); a matching `PASSIVRYGNINGNAVN` is included. The paper reports 57.8% unknown, 2.1% exposed, 40.1% not exposed **among records** in the 2019 extract. Reported coverage starts mainly with 2012 birth cohorts.
- `simulate_breastfeeding()`: one row for a recorded infant, with `DATOSTOPPET` and `VARIGHED_DAGE`. Noninitiation usually means no record; no record is **not equivalent to no breastfeeding**. The simulated distribution targets an approximate median 126 days and interquartile range 49–165 days; rare zero-day observations are deliberately retained.
- All three childhood tables have CPR, birth date, sex, municipality and region columns in historical register-like uppercase naming. School and school-group identifiers are omitted by request.

**A real-world schema change:** in February 2026 the Danish Health Data Authority announced a restructured National Child Health Register that combined the former three datasets into a single `Boernemaaling` table. This teaching project **intentionally reproduces the older three-table layout documented in the 2023 paper**, as requested.

## Deaths and emigrations: rates and interpretation

The event generators simulate **age/sex-specific piecewise exponential candidate event times**, with the first observed event retained. Defaults are in `reference/event_rates_teaching.csv`. Death rates at young ages are low; therefore precision of Aalen–Johansen analyses with small samples may be limited. Emigration is permanent in this simplified model; deaths after emigration are *not* observed as domestic deaths. In `_targets.R`, the candidate emigration dates are generated first. Deaths are then retained only if they occur before candidate emigration; finally, `finalize_emigrations()` removes candidate emigrations after earlier deaths. There are no contradictory dates or observations after the first exit.

We checked the corresponding official Statistics Denmark StatBank table **DOD** (deaths by age and sex) and **UDVAN** (emigrations by age and sex), and used age-specific mortality magnitudes comparable to accessible public life-table data. **Important qualification:** the tabulated simulation hazards are **transparent, plausible teaching approximations**, **not directly exported or fitted rates from the 2025 StatBank tables**. In particular, age-specific emigration hazards vary with citizenship, origins and denominators; these have not been calibrated to exact person-years. The `event_rates_file` can be replaced with locally checked age-specific person-time rate estimates. **Do not describe the generated event counts as official Danish estimates.**

For teaching competing-risk event types, define the first observed event among (1) emigration and (2) death while still resident. Such a cumulative incidence is about **exit from the resident/alive state**, not the biological risk of death in a population followed regardless of emigration.

## Files

- `simulate_child_register.R`: all generation, helper, validation and writer functions
- `_targets.R`: ready-to-run pipeline
- `_targets_example.R`: same example pipeline for copying elsewhere
- `example_run.R`: manual generating and data.table cleaning/regression example
- `reference/iotf_lms.csv`, `reference/iotf_cutoffs.csv`: IOTF threshold reference
- `reference/event_rates_teaching.csv`: editable age/sex-specific annual hazards
- `DATA_DICTIONARY.md`: precise columns and units
- `SIMULATION_SPEC.md`: decisions and intentional limitations

## Sources

- Andersen MP, Wiingreen R, Eroglu TE, et al. **The Danish National Child Health Register**. *Clinical Epidemiology* 2023;15:1087-1094. https://doi.org/10.2147/CLEP.S423587
- Historical BDB columns, Danish National Archives: https://digidata.rigsarkivet.dk/aflevering/20353/table/maalinger
- Danish Health Data Authority, 2026 BDB restructure: https://sundhedsdatastyrelsen.dk/data-og-registre/forskerservice/om-forskerservice/nyheder-fra-forskerservice/2026/boernedatabasen-bdb-er-nu-tilgaengelig-i-en-ny-og-opdateret-version
- Cole TJ, Lobstein T. **Extended international (IOTF) BMI cut-offs for thinness, overweight and obesity**. *Pediatric Obesity* 2012. https://doi.org/10.1111/j.2047-6310.2012.00064.x
- Source for reference LMS values from the earlier package: https://github.com/molne1/Comparing-child-BMI/blob/main/assets/2024_05_14_IOTF.csv
- Karlberg J. **A Biologically-Oriented Mathematical Model (ICP) for Human Growth**. *Acta Paediatrica* 1989. https://doi.org/10.1111/j.1651-2227.1989.tb11199.x
- Cole TJ, Donaldson MDC, Ben-Shlomo Y. **SITAR—a useful instrument for growth curve analysis**. *International Journal of Epidemiology* 2010. https://doi.org/10.1093/ije/dyq115
- Statistics Denmark, deaths by age and sex (`DOD`): https://m.statbank.dk/TableInfo/DOD
- Statistics Denmark, emigrations (`UDVAN`): https://m.statbank.dk/TableInfo/UDVAN?lang=en
- Denmark publicly displayed age-specific mortality levels (2026 projection for scale, NOT the 2025 StatBank estimate): https://www.populationpyramid.net/mortality/denmark/2026/
