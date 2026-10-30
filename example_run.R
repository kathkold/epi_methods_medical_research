# Manually run the synthetic register generators (no targets dependency).
# source("example_run.R") from the project root.
# Only data.table is needed.
source("simulate_child_register.R")
library(data.table)

sample_size <- 25000L
administrative_censoring <- as.Date("2025-12-31")

population <- simulate_population(
  sample_size, administrative_censoring, seed = 101L)
latent_traits <- simulate_latent_traits(
  sample_size, administrative_censoring, population, seed = 102L)
emigration_candidates <- simulate_emigrations(
  sample_size, administrative_censoring, population, seed = 103L)
deaths <- simulate_deaths(
  sample_size, administrative_censoring, population,
  emigrations = emigration_candidates, seed = 104L)
emigrations <- finalize_emigrations(emigration_candidates, deaths)

child_result <- simulate_child_measurements(
  sample_size, administrative_censoring, population, latent_traits,
  deaths, emigrations, return_details = TRUE, seed = 105L)
child_measurements <- child_result$observed

smoking <- simulate_smoking(
  sample_size, administrative_censoring, population, deaths, emigrations,
  seed = 106L)
breastfeeding <- simulate_breastfeeding(
  sample_size, administrative_censoring, population, deaths, emigrations,
  seed = 107L)

adult_result <- simulate_adult_weight(
  sample_size, administrative_censoring, population, latent_traits,
  child_measurements, deaths, emigrations,
  survey_date = as.Date("2025-06-30"),
  selected = .80,
  reason_not_selected = ~ I(bmi < 25) + I(sex == "M") +
                          I(healthcare_need == 0),
  return_details = TRUE, seed = 108L)
adult_weight <- adult_result$observed

# Validation: throw an error on broken person/date links (measurement VALUE
# errors are intentional; do not assert that all BMI values are plausible).
validation <- validate_simulated_data(
  population, child_measurements, smoking, breastfeeding,
  adult_weight, emigrations, deaths, administrative_censoring,
  measurement_audit = child_result$audit,
  adult_selection_audit = adult_result$selection_audit)
print(validation)

# Three illustrative teaching operations in data.table:
# 1) calculate BMI from recorded anthropometry and retain plausible values;
# 2) reduce repeated measurements to one observation near age 15;
# 3) link to age-25 survey and run a straightforward linear regression.
m <- unique(copy(child_measurements))
m[, age := as.numeric(DATE - FOEDSELSDATO) / 365.2425]
m[, bmi := (VAEGT_GRAM / 1000) / (HOEJDE_CM / 100)^2]
clean <- m[
  HOEJDE_CM >= 45 & HOEJDE_CM <= 210 &
    VAEGT_GRAM >= 2000 & VAEGT_GRAM <= 200000 &
    bmi >= 10 & bmi <= 50
]

adolescents <- clean[age >= 12 & age < 18]
adolescents[, distance_to_15 := abs(age - 15)]
setorder(adolescents, cpr, distance_to_15, DATE)
adolescents <- adolescents[, .SD[1L], by = cpr][,
  .(cpr, adolescent_bmi = bmi)]

linked <- merge(adolescents,
                adult_weight[, .(cpr, adult_bmi = bmi)], by = "cpr")
linked <- merge(linked, population[, .(cpr, sex)], by = "cpr")
cat("Linked adolescent/adult observations: ", nrow(linked), "\n")
if (nrow(linked) >= 20L) {
  fit <- lm(adult_bmi ~ adolescent_bmi + sex, data = linked)
  print(summary(fit))
}

# Optional file exports (teacher-only traits are never included here).
# write_simulated_dataset(population, "population")
# write_simulated_dataset(child_measurements, "child_measurements")
