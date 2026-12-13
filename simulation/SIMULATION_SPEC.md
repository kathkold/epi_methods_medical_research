# Approved teaching simulation specification — revision for new prompt

## Purpose
- Individual-level, linked synthetic datasets modeled on the Danish National Child Health Register (historical Andersen et al. 2023 layout).
- Epidemiological Methods in Medical Research PhD teaching: `data.table`, data cleaning, descriptive plots, simple regression, and `targets`. No repeated-measures regression or causal inference required.
- One data-generation function **per dataset**. All have `sample_size` and `administrative_censoring=as.Date("2025-12-31")` arguments. All share a single master population rather than independently sampling IDs.

## Data generated
1. Population — fake `cpr`, DOB, sex, synthetic municipality, real Danish region labels.
2. Child measurements — repeated dates (2009–2025), height cm, weight grams, IOTF BMI category code/name, historical common background columns, observation setting. Errors, duplicates, and missing records are included.
3. Smoking — one record/child, passive smoking category 0 exposed / 1 not exposed / 2 unknown, separate function.
4. Breastfeeding — one record/child who initiates and is recorded, days to end of exclusive breastfeeding; separate function.
5. Adult weight — selected cross-sectional survey at approximately 25 years, with `survey_date`, `selected`, and `reason_not_selected` formula.
6. Emigrations — provisional date followed by first-event reconciliation; final date and CPR.
7. Deaths — death date and CPR only if death precedes candidate emigration.
8. Latent traits and internal error/selection audits; NOT public datasets.

## Biological simulation
- Infancy weight and length growth, pubertal height spurt, early BMI peak and adiposity rebound. Persistent person effects and varying pubertal tempo.
- Curves are illustrative and not calibrated to Danish/WHO percentiles; classifications are based on the included age/sex-specific IOTF cutoff table for ages 2 to under 18.
- Adult BMI follows a persistent childhood component plus new unmeasured adult lifestyle and random adiposity changes, yielding imperfect tracking.

## Observational design
- Default 1995–2025 birth years; all public dates censored by administrative cutoff.
- Children born earlier than 2009 have no measurement before registry creation; pre-2012 reporting incomplete; reporting falls somewhat after 2017.
- Survey date defaults to 2025-06-30; eligible children have register measurements and are alive/resident and ages 24.5–25.5 on that day. Exactly `round(selected*n_eligible)` are observed.
- Selection formula is a one-sided model-matrix construction: higher standardized model score increases chance of **nonselection**. With `~1` or strength 0, selection is approximately random.
- Emigration is permanent in the model. The pipeline resolves independent candidate dates: death after emigration is unobserved, and emigration after death is discarded; no measurements on/after emigration or death. Events are age/sex-specific first-event hazards. Rates are transparent teaching approximations rather than fully calibrated official 2025 event rates.

## Data quality
- Long-format irregular child observations, some children entirely absent, capture variation by municipality and calendar year, occasional missing heights/weights, numeric digit errors, copied heights/weights, inconsistent categories and duplicate rows.
- The measurement audit identifies errors; the teaching file contains the recorded values.
- No deliberately broken DOB/date/CPR links: the main teaching goal includes both real-world data entry errors and a logically coherent longitudinal event history.

## Output and access
- Use `simulation/_targets.R`, which calls each simulator separately, validates all tables, and saves the synthetic datasets as `data/{name}.{rds,csv}`.
- Latent factors, child measurement error audit, age-25 selection audit and validation report are retained as targets in the local `simulation/_targets/` cache.
- `simulation/reference/event_rates_teaching.csv` and `simulation/reference/iotf_cutoffs.csv` are file targets so updates invalidate downstream simulations appropriately. The `emigration_candidates` target is an intermediate simulation result; the exported `emigrations` target is produced by `finalize_emigrations(emigration_candidates, deaths)`.

## Remaining intentional simplifications
- No migration back into Denmark or multiple exits; no cross-calendar changes in death hazards.
- Municipalities have fictional S-prefixed codes. Historical variables are represented, not literal Danish official code lists or the 2026 restructured BDB schema.
- Real Denmark-wide death/emigration event rates would require age/sex/year-specific person-years from StatBank for an exact calibration. The included values are plausible approximations for teaching.

## ADHD outcome

- Generate a **separate sparse diagnosis table**, with one first diagnosis per person:
  `cpr`, `adhd_date`, `icd10`.
- Model age-, sex-, calendar-time-, and latent-factor-dependent first hospital
  diagnosis; ignore medication-only ascertainment.
- Do not generate diagnoses after death, emigration, or administrative cutoff.
- Preserve an association with childhood BMI through **shared unmeasured
  characteristics**, rather than by treating BMI as a cause of ADHD.
- The resulting data are intended for cohort building, exclusion of prevalent
  ADHD, logistic/Poisson regression or simple time-to-event exercises.
- Illustrative first-diagnosis hazards; not a reproduction of official rates.
