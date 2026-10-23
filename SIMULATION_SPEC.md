# Agreed specification - PhD epidemiology simulated registers (revised October 2026)

## Goal

Reproducible `data.table` R simulation of synthetic Danish-style linked register data for **data cleaning, descriptive plots and simple regression**. Use one consistent synthetic cohort throughout the course and provide a minimal `targets` pipeline. **Repeated-measures regression and causal inference are not course objectives.**

## Population and time

- Default `n = 50,000` (may be reduced to 20,000 or increased for exercises).
- Birth years 1995 through 2025 (uniformly sampled for teaching, not a reproduction of Danish cohort sizes).
- **Historic snapshot: 31 December 2025** (adjustable, no future-dated records).
- National Child Health Register-style measurements begin no earlier than **1 January 2009**; reporting before 2012 less complete, and reporting after 2017 moderately reduced (assumed values for later years).
- Age-25 status can be observed for older cohorts. These people cannot also have infant/age-6 child-health observations within this window. The adult BMI linkage exercise should use adolescent BMI at ~12-17 years.

## Datasets

1. `population`: one `cpr` per person, `birth_date`, `sex`, fictitious `municipality`, `region`.
2. `child_measurements`: repeated, irregular records containing original-style dates, weight grams, height cm, sex, DOB, municipality/region code and name, age in years/months, IOTF BMI code and label. No school code, name or school-group fields. A `source` column denotes simulated measurement setting.
3. `parental_education`: auxiliary fictitious linked register with low/medium/high education, useful for joins and simple regression.
4. `adult_weight`: one selective observed weight/BMI/height/weight status at approximately age 25 among ~80% of *eligible* people. Probability of measurement relates to latent BMI, sex and education.
5. `emigrations`: `cpr`, `emigration_date`.
6. `deaths`: `cpr`, `death_date`.

Emigration and death are mutually exclusive as **first transitions** while resident; no simulated measurement occurs after either. Some children never enter the anthropometry table.

## Realistic growth and BMI classification

- Height and BMI use age/sex-specific **illustrative** means and SDs and individual correlated random effects, with temporary puberty shift. Height and weight rise plausibly on average.
- Height is rounded to 0.5 cm; weight to 10 g. Small instrument noise precedes data-entry errors.
- Child BMI categories (underweight, normal, overweight, obesity) are computed using **Cole and Lobstein (2012) IOTF** age- and sex-specific cutoff curves; the adult-equivalent thresholds at age 18 are 18.5, 25 and 30 kg/m2. The simulation interpolates the half-year reference between ages 2 and 18.
- For ages younger than two years BMI category is `NA`.
- Codes 1-4 are **synthetic teaching codes** and not asserted to be the official register dictionary.

## Incompleteness, selection and data cleaning

- Capture varies by visit/setting, calendar year, municipality (one municipality with technical underreporting), and modestly by parental education. Selection can be discussed but need not be modeled statistically.
- Introduce ~0.6% altered height/weight entries, ~0.4% missing values per field, ~0.8% duplicated rows and ~0.2% altered category codes among eligible rows. Parameters are adjustable; combined errors may overlap. These are exercise rates rather than paper-based estimates.
- Errors include misplaced digits, copying height as weight, abrupt 12-cm lower height, item missingness and category disagreements. Clean measurements and flags are provided only to instructors.
- Some older/younger cohorts have sparse child measurements because no historical opportunity is observable before 2009 or after 2025. Do not force everyone to have a complete childhood trajectory.

## Time-to-event data

- Death/emigration follow age-specific piecewise constant event rates through the 2025 snapshot. Infant mortality higher, childhood mortality low. Parameter defaults preserve roughly realistic magnitude, **not validated Danish cohort-specific annual rates**.
- Aalen-Johansen can be used to teach competing *first recorded transitions* (domestic death/emigration). Emigration is a censoring event for total-mortality targets, and should not automatically be interpreted as a cause of death.
- Do not increase the mortality hazard just to secure statistical power.

## Deliverables

- R generator, validator and exporters (`.csv` and `.rds`).
- Data dictionary.
- Instructor-only population truth, clean measurement table and row-level audit.
- `targets` pipeline showing generation, joins, BMI calculation and regression.
- Validation checks for linkages, chronological order, age-25 eligibility, historical cutoff, duplicate and error counts, and approximate selection probability.

## Known simplifications

The source register also contains smoking, breastfeeding, school-level variables and (in an archive dictionary) a distinct SST BMI category; these are not simulated in this **anthropometry-focused** exercise. `OPRETTELSESDATO`, age and sex/municipality/region code/name variables are retained for register realism. Municipality codes and numeric category codes are synthetic; there is no claim of validation against Danish reference growth curves or actual migration/emigration hazards.
