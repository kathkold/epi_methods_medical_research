# Epidemiological Methods in Medical Research

This project simulates linked Danish-style health registers for teaching. All records and personal identifiers are synthetic.

| Folder | Contents |
| --- | --- |
| [simulation/](simulation/) | R generators, the targets pipeline, reference tables, simulation notes and tests |
| [data/](data/) | Eight teaching registers in CSV and RDS formats, with a data dictionary |

## Generate the teaching data

Open `epi_methods_medical_research.Rproj` in RStudio. From the project root, run:

```r
install.packages(c("data.table", "targets"))  # Run once if needed.
source("simulation/run.R")
targets::tar_read(validation, store = "simulation/_targets")
```

From a terminal at the project root, the equivalent generation command is `Rscript simulation/run.R`. The pipeline validates the linked registers before writing them to `data/`. It uses fixed seeds and defaults to 50,000 people, a survey date of 30 June 2025 and an administrative cutoff of 31 December 2025. Edit these settings in [simulation/_targets.R](simulation/_targets.R).

Latent traits, audit tables and validation results are available through `targets::tar_read()` using the local `simulation/_targets` store. For example, read `measurement_audit` for the injected measurement errors or `adult_selection_audit` for the survey selection results. Git ignores the cache. For a manual run with only `data.table`, use `source("simulation/example_run.R")`.

## Share the data on GitHub

Copy the contents of [data/](data/) into a teaching repository, either at its root or in its own `data/` folder. The included [data dictionary](data/README.md) describes the columns, code values, units and linkage ID. Exercises can be added when their new structure is ready.
