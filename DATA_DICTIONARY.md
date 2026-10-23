# Data dictionary (synthetic; all identifiers fictitious)

## population (one row per person)

| Variable | Type | Description |
|---|---|---|
| `cpr` | character | Unique `SIM########`, **not** a real CPR number |
| `birth_date` | Date | Date of birth |
| `sex` | character | `F` or `M` |
| `municipality` | character | Fictional residence code `M001`-`M025` |
| `region` | character | One of five named Danish-style regions; residence is treated as fixed |

## child_measurements (zero or more rows per person)

| Variable | Type | Description |
|---|---|---|
| `cpr` | character | Foreign key to `population` |
| `DATE` | Date | Actual day of the child-health height/weight measurement |
| `OPRETTELSESDATO` | Date | Date of record creation; no earlier than measurement and not later than snapshot |
| `FOEDSELSDATO` | Date | Child's date of birth (repeat on every row) |
| `ALDER_AAR` | integer/numeric | Completed age in years (approximation via elapsed days / 365.25) |
| `ALDER_MAANED` | integer | Completed age in months (calendar month/day calculation) |
| `KOENSKODE` | integer | 1=Boy, 2=Girl (teaching mapping) |
| `KOENSNAVN` | character | `Boy` / `Girl` |
| `KOMMUNEKODE` | character | Fictitious municipality code |
| `KOMMUNENAVN` | character | Fictitious municipality name |
| `REGIONSKODE` | character | Fictitious region code R1-R5 |
| `REGIONSNAVN` | character | Region name |
| `HOEJDE_CM` | numeric | Height in cm, rounded to 0.5 cm before errors |
| `VAEGT_GRAM` | integer | Weight in grams, rounded to 10 g before errors |
| `BMIKATEGORIKODE` | integer | **Synthetic** category code 1=underweight; 2=normal weight; 3=overweight; 4=obesity. Not an official DK code dictionary. Missing before age two |
| `BMIKATEGORINAVN` | character | `Underweight`, `Normal weight`, `Overweight`, `Obesity`; missing before age two |
| `source` | character | **Additional educational field**, `health_nurse`, `gp_or_nurse`, or `school_nurse`; setting inferred by offered visit (not a direct official variable) |

The IOTF categories use age- and sex-specific body mass index cutoffs and may **disagree with height/weight** after deliberately injected errors. It is intentional that the table contains exactly duplicated records and impossible values.

## parental_education (one row per person)

| Variable | Type | Description |
|---|---|---|
| `cpr` | character | Foreign key |
| `parent_education` | character | `Low`, `Medium`, `High` |

This is a **fictional auxiliary linkage**; it is not part of the actual child health measurement table.

## adult_weight (selected, one row per eligible measured person)

| Variable | Type | Description |
|---|---|---|
| `cpr` | character | Foreign key |
| `measurement_date` | Date | Measurement near 25th birthday |
| `height_cm` | numeric | Adult measured height in cm |
| `weight_kg` | numeric | Adult measured weight in kg |
| `bmi` | numeric | Weight/height squared, rounded to 1 decimal |
| `weight_status` | character | Adult categories: underweight <18.5, normal [18.5,25), overweight [25,30), obesity >=30 |

Approximately 80% of those **eligible** (alive, resident, at least approximately age 25 by snapshot) are recorded, not 80% of the entire population. Recording is selective.

## emigrations and deaths

| Dataset | Columns | Description |
|---|---|---|
| `emigrations` | `cpr`, `emigration_date` | First emigration from simulated domestic observation before cutoff |
| `deaths` | `cpr`, `death_date` | First recorded domestic all-cause death before cutoff |

A person has at most one of these two first-transition records in this simplified simulation. Events are only recorded through 2025-12-31.

## Instructor-only tables

- `teacher_truth`: latent body-size effects, population selection variables, actual first events, adult date, `eligible_for_adult`, `adult_measurement_prob`, `adult_observed`, `latent_bmi_at_25`.
- `teacher_clean_measurements`: same student fields *before error injection*, plus `source_measurement_id`.
- `teacher_record_audit`: `row_in_student_file` maps **exactly** to the 1-based CSV/RDS row position; `source_measurement_id` maps to clean measurement, including duplicates; height/weight errors, category error, missingness flags, `is_duplicate`, and underlying true growth values.

## References

Andersen et al. (2023), doi:10.2147/CLEP.S423587; Cole & Lobstein (2012), doi:10.1111/j.2047-6310.2012.00064.x. `reference/iotf_cutoffs.csv` uses international age/sex cutoffs; codes are chosen for the course.
