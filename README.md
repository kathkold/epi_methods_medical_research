# Synthetic Danish-style child health register: PhD course edition

This is a reproducible R / `data.table` simulator for *Epidemiological Methods in Medical Research*. It creates **synthetic** linked registers for data cleaning, descriptive epidemiology, basic regression, and introductory follow-up analysis. No real persons or real CPR numbers are used.

The design is informed by Andersen MP et al., *The Danish National Child Health Register*, *Clinical Epidemiology* 2023;15:1087-1094, https://doi.org/10.2147/CLEP.S423587.

## What has changed in this version

- **Historical snapshot, no future follow-up:** measurements can only occur from **1 January 2009 through 31 December 2025**.
- **Birth cohorts 1995-2025:** some children can reach age 25, but older cohorts have only later childhood/adolescent growth measurements in this register. **Age-6 BMI cannot be linked to age-25 BMI within this historical period.** Use an adolescent assessment for the adult regression exercise.
- **Adult weight:** targeted to **80% of people eligible at approximately age 25**, conditional on living in Denmark and being alive at the measurement date. Selective measurement is associated with unobserved adiposity, sex and education. The 80% target is a *teaching assumption*, not a Danish health-service statistic.
- **Mortality:** piecewise age-/sex-specific, *low* rates, with a much higher infant rate. Numbers are kept realistic rather than inflated for statistical power.
- **IOTF BMI categories:** sex- and age-dependent cutoffs for ages 2 to under 18, based on Cole & Lobstein 2012. The underlying height/BMI growth trajectories remain illustrative.
- **Measurement fields:** original-style uppercase anthropometry and background codes/names. School and school-group fields are omitted by choice.
- Separate teacher-only clean measurement values, true growth variables, and row-level error audit. No truth indicators leak into student files.

## Install and run

Run commands from the folder containing `simulate_child_register.R` and `reference/`:

```r
install.packages("data.table")
source("simulate_child_register.R")

sim <- simulate_child_register(n = 50000L, seed = 2026L)
validate_child_register(sim)
write_child_register(sim, directory = "data/synthetic")
```

Or run `source("example_run.R")`. A small run is useful when developing exercises:

```r
sim <- simulate_child_register(n = 3000L, seed = 2026L)
```

For a `targets` example, install `targets`, copy `_targets_example.R` to `_targets.R` and run `targets::tar_make()`. Both `simulate_child_register.R` and the IOTF reference CSV must remain in the project folder.

### Files created by `write_child_register()`

Student tables (each CSV plus RDS, in `data/synthetic/`):

| File | Granularity |
|---|---|
| `population` | one row per fictitious person |
| `child_measurements` | zero to many rows per child |
| `parental_education` | one row per person; fictional auxiliary register |
| `adult_weight` | one observation near age 25 for a **selected subset** |
| `emigrations` | `cpr`, `emigration_date`; one first emigration event per person |
| `deaths` | `cpr`, `death_date`; one first domestic death per person |

Instructor-only files (RDS, in `data/instructor/`):

- `teacher_truth.rds`: true random effects, follow-up dates, eligibility and adult selection probabilities.
- `teacher_clean_measurements.rds`: pre-error height, weight and IOTF categories indexed by `source_measurement_id`.
- `teacher_record_audit.rds`: one row **in the same row order as the student measurements**; has `row_in_student_file`, source IDs, true values and indicators of introduced problems.
- `validation_summary.csv`: simple distribution and consistency summary.

Do **not** distribute the R generation script, reference audit, or teacher datasets to students if the data-cleaning exercises should be blinded. The IOTF cutoffs themselves are not instructor secrets.

## What is realistic and what is deliberately synthetic?

**Register-informed:** irregular measurements; more infant observations; health nurse, GP and school health settings; municipality- and year-dependent reporting; missing children; incomplete height/weight; occasional digit errors, copied values and duplicate rows. The paper reports a median of four measurements per recorded child (IQR 2-6), and warns about incomplete reporting before 2012 and decreasing completeness after 2017.

**Illustrative, NOT calibrated to nationwide rates:** municipality codes, growth curve means/variances, underreporting probabilities for 2018-2025, child education effects, event hazards, adult measurement probability and sample birth-cohort distribution. These are pedagogical assumptions. For children born earlier than 2009, no synthetic child-health measurement predates register inception.

**Important difference in IOTF codes:** the category *thresholds* use the published 2012 international reference, but the integers 1 (underweight), 2 (normal weight), 3 (overweight), 4 (obesity) are teaching codes, **not claimed to reproduce official Danish register code values**. IOTF BMI category is not defined for children younger than two years.

**Emigration and competing risks:** emigration stops observation of deaths *within the Danish study population*. It should normally be treated as censoring when targeting all-cause mortality, not as a biological competing cause of death. For a basic Aalen-Johansen teaching example, define mutually exclusive *first observed transition from resident/alive* to either emigration or domestic death and interpret the resulting cumulative incidences accordingly. Events are not simulated after emigration.

## Included files

- `simulate_child_register.R` - main simulator, validator, CSV/RDS writer
- `example_run.R` - minimal data cleaning, linkage and linear regression example
- `_targets_example.R` - demonstration targets pipeline
- `reference/iotf_lms.csv` - published IOTF age/sex LMS coefficients (2-18 years)
- `reference/iotf_cutoffs.csv` - derived cutoffs for underweight (18.5), overweight (25) and obesity (30) at age 18
- `DATA_DICTIONARY.md` - full field descriptions
- `SIMULATION_SPEC.md` - agreed specification and caveats

## Academic references

1. Andersen MP et al. The Danish National Child Health Register. *Clinical Epidemiology*. 2023;15:1087-1094. https://doi.org/10.2147/CLEP.S423587
2. Cole TJ, Lobstein T. Extended international (IOTF) body mass index cut-offs for thinness, overweight and obesity. *Pediatric Obesity*. 2012;7(4):284-294. https://doi.org/10.1111/j.2047-6310.2012.00064.x
3. Processed LMS coefficients: https://github.com/molne1/Comparing-child-BMI/blob/main/assets/2024_05_14_IOTF.csv (repackaged from the study supplement; 0.5-year interpolation grid). `reference/iotf_cutoffs.csv` was recomputed from these coefficients, applying each age-18 adult-equivalent BMI threshold to the sex-specific LMS curve at each age.
