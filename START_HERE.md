# START HERE - complete corrected simulation (26 October 2026)

This directory is a **complete project**. It contains all R scripts, all required reference CSV files, the `targets` pipeline, examples, and a regression test. You do not need to copy fixes out of the chat or combine earlier versions.

## Most reliable setup

1. **Extract the whole ZIP**. Keep the included `child_register_simulation/` folder and the `reference/` subfolder intact.
2. **Open RStudio** and set the working directory to the extracted `child_register_simulation/` folder. For example, use **Session > Set Working Directory > Choose Directory...** and choose the folder containing `_targets.R`.
3. In the R console, run:

   ```r
   install.packages(c("data.table", "targets"))  # only if missing
   getwd()
   file.exists("_targets.R")
   file.exists("reference/event_rates_teaching.csv")
   file.exists("reference/iotf_cutoffs.csv")
   targets::tar_make()
   targets::tar_read(validation)
   ```

   All three `file.exists()` checks should return `TRUE`.

4. Student-facing data are saved as **CSV and RDS** under `data/students/`; instructor-only audit data under `data/instructor/`.

## Important: do not mix versions

The corrected `_targets.R` creates `emigration_candidates`, then deaths conditional on those candidates, then final `emigrations` through `finalize_emigrations()`; it also creates the measurements and the age-25 survey. Use the **R scripts together from this one ZIP**, rather than replacing isolated targets with the copy-paste snippet from the conversation.

For the cleanest restart, extract this archive into a **new empty folder** and start from there. An older project directory may contain old `_targets/` state from an earlier script.

## Optional quick manual example (without targets)

```r
source("example_run.R")
```

## Minimal regression test (without targets)

```r
source("tests/test_first_event_reconciliation.R")
```

## Troubleshooting

- Error stating that `reference/event_rates_teaching.csv` is missing: you are likely not running R from the folder containing `_targets.R`, or the `reference` subfolder was not extracted.
- Warnings saying a package was built under a slightly different R version generally do not explain event-validation failures.
- For further debugging run `targets::tar_meta(fields = c(name, error, warnings), complete_only = TRUE)` and copy the relevant error.

**Verification status:** The archive structure and required file paths have been checked here. R execution has not been tested in this environment because R is not installed.
