# Standalone test, run from the project root (after installing data.table):
# source("simulation/tests/test_adhd_structure.R")
source("simulation/simulate_child_register.R")
library(data.table)
n <- 1500L
cutoff <- as.Date("2025-12-31")
p <- simulate_population(n, cutoff, seed = 21L)
latent <- simulate_latent_traits(n, cutoff, p, seed = 22L)
e_candidates <- simulate_emigrations(n, cutoff, p, seed = 23L)
d <- simulate_deaths(n, cutoff, p, e_candidates, seed = 24L)
e <- finalize_emigrations(e_candidates, d)
a <- simulate_adhd(n, cutoff, p, latent, d, e, seed = 25L)
stopifnot(
  is.data.table(a),
  identical(names(a), c("cpr", "adhd_date", "icd10")),
  !anyDuplicated(a$cpr),
  all(a$cpr %in% p$cpr),
  all(a$icd10 %in% c("F90.0", "F90.1", "F90.8", "F98.8")),
  all(a$adhd_date <= cutoff),
  all(a$adhd_date >= as.Date("2000-01-01")),
  all(a$adhd_date > p$birth_date[match(a$cpr, p$cpr)])
)
if (nrow(a)) {
  v <- .with_vitals(p, d, e, cutoff)
  stops <- v$last_possible_date[match(a$cpr, v$cpr)]
  stopifnot(all(a$adhd_date < stops))
}
cat("ADHD structure test passed; first diagnoses:", nrow(a), "\n")
