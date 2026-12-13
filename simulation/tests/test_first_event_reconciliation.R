# Run from project root after installing data.table:
# Rscript simulation/tests/test_first_event_reconciliation.R
source("simulation/simulate_child_register.R")
library(data.table)

candidate <- data.table(
  cpr = c("A", "B", "C"),
  emigration_date = as.Date(c("2019-08-01", "2020-06-01", "2021-01-01"))
)
# A died before its candidate emigration; B emigrated without an observed death.
deaths <- data.table(cpr = "A", death_date = as.Date("2019-07-20"))
final <- finalize_emigrations(candidate, deaths)
stopifnot(setequal(final$cpr, c("B", "C")))
stopifnot(length(intersect(final$cpr, deaths$cpr)) == 0L)

# Deaths after candidate emigration must be removed by simulate_deaths(),
# NOT passed as domestic deaths to finalize_emigrations().
bad_deaths <- data.table(cpr = "B", death_date = as.Date("2020-07-01"))
err <- tryCatch(finalize_emigrations(candidate, bad_deaths), error = identity)
stopifnot(inherits(err, "error"))

cat("Competing-event reconciliation checks passed.\n")
