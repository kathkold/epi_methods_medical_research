# Synthetic teaching data

These eight registers are simulated for the PhD course Epidemiological Methods in Medical Research. The default cohort has 50,000 people and an administrative cutoff of 31 December 2025. Each register is available as CSV and RDS.

Each `cpr` is an intentionally **invalid synthetic** ID (format `SIM000000001`), which is stable across tables. R `Date` columns are preserved in `.rds` files; parse them after CSV import as needed.

## population — one row/person
| Column | Meaning |
|---|---|
| `cpr` | Stable synthetic ID, character |
| `birth_date` | Date of birth (Date) |
| `sex` | `F` or `M`, biological sex (illustrative) |
| `municipality` | Synthetic municipality code `S001`–`S025` (not official) |
| `municipality_name` | Fictional municipality label |
| `region` | One of the five actual Danish region labels |
| `region_code` | Corresponding Danish region identifier (1081–1085) |

## child_measurements — repeated rows/person
| Column | Meaning |
|---|---|
| `cpr` | Child ID |
| `DATE` | Measurement date, from 2009 onward |
| `OPRETTELSESDATO` | Simulated date record entered in register, on/after `DATE` |
| `FOEDSELSDATO` | DOB, redundant registry-style field |
| `ALDER_AAR` | Completed calendar years at measurement |
| `ALDER_MAANED` | Completed calendar months at measurement |
| `KOENSKODE` / `KOENSNAVN` | `1` Boy / `2` Girl (teaching coding) |
| `KOMMUNEKODE` / `KOMMUNENAVN` | Synthetic municipality code/name |
| `REGIONSKODE` / `REGIONSNAVN` | Region code/name |
| `VAEGT_GRAM` | Measured weight in **grams**, possibly erroneous or NA |
| `HOEJDE_CM` | Measured height/length in **centimeters**, usually 0.5 cm precision; occasionally erroneous or NA |
| `BMIKATEGORIKODE` | 1=underweight, 2=normal, 3=overweight, 4=obesity. NA if younger than 2. These are **teaching codes** |
| `BMIKATEGORINAVN` | Text category of IOTF classification |
| `MEASUREMENT_SETTING` | `Health nurse`, `GP/health nurse`, or `School nurse` |

Records may be duplicated exactly; deliberate entry errors can produce disagreement with BMI recalculated from recorded measurements. IOTF threshold values vary continuously with age (interpolated from half-yearly values).

## smoking — one row/registered child
Historical register-like columns: `cpr`, `DATE` (assessment), `FOEDSELSDATO`, `KOENSKODE`, `KOENSNAVN`, `KOMMUNEKODE`, `KOMMUNENAVN`, `REGIONSKODE`, `REGIONSNAVN`.

| Column | Meaning |
|---|---|
| `PASSIVRYGNINGKODE` | **0 = exposed** to indoor tobacco smoke; **1 = not exposed**; **2 = unknown** |
| `PASSIVRYGNINGNAVN` | `Exposed`, `Not exposed`, `Unknown` |

**Unknown (code 2) is distinct from having no row in the table.**

## breastfeeding — one row/registered child
Historical common columns: `cpr`, `FOEDSELSDATO`, `KOENSKODE`, `KOENSNAVN`, `KOMMUNEKODE`, `KOMMUNENAVN`, `REGIONSKODE`, `REGIONSNAVN`.

| Column | Meaning |
|---|---|
| `DATOSTOPPET` | Date exclusive breastfeeding reportedly ended |
| `VARIGHED_DAGE` | Duration of exclusive breastfeeding in completed days; usually 1–365; occasional 0 |

Absence from this table does not imply zero duration or no breastfeeding.

## adult_weight — one row/selected age-25 respondent
| Column | Meaning |
|---|---|
| `cpr` | Person ID, previously represented in child register |
| `measurement_date` | Date of cross-sectional age-25 survey |
| `weight_kg` | Adult measured weight in kilograms |
| `height_cm` | Adult measured height in centimeters |
| `bmi` | Adult measured BMI kg/m², rounded to 0.1 |
| `weight_status` | `Underweight` (<18.5), `Normal weight` (18.5–<25), `Overweight` (25–<30), `Obesity` (>=30) |

## emigrations and deaths — one row/event
| Dataset | Columns |
|---|---|
| `emigrations` | `cpr`, `emigration_date` |
| `deaths` | `cpr`, `death_date` |

No person has both event types in the generated Danish resident follow-up. The pipeline first generates candidate emigration dates, retains deaths occurring before candidate emigration, then removes candidate emigrations after death. Emigration is permanent and subsequent foreign death is not observed. Both events are first events, not exact competing biological causes of death.

## adhd — one row/first hospital-recorded diagnosis
| Column | Meaning |
|---|---|
| `cpr` | Person identifier, linkable to other synthetic registers |
| `adhd_date` | Date of **first recorded** hospital/specialist ADHD diagnosis (not symptom onset), Date |
| `icd10` | ICD-10 diagnosis code: `F90.0`, `F90.1`, `F90.8` or `F98.8` |

There are no explicit non-cases in this table: people without a recorded
hospital diagnosis have no row. Diagnoses can precede a student's defined
baseline and can occur into young adulthood. Register start: 1 Jan 2000;
follow-up ends on the study cutoff, death, or emigration, whichever is earliest.
Prescription-only ADHD is deliberately not captured. Shared simulated characteristics contribute to the association with childhood BMI.

## Data-format caveats

- CSV date columns may need parsing as Date with `as.Date()`; RDS preserves types.
- `municipality` and `region` are stored at an illustrative single residence, not a full residential address history.
- Common register-style code and text columns are supplied, but not an official copy of the Danish variable code tables.
