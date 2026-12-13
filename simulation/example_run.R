# Manually run the synthetic register generators (no targets dependency).
# source("simulation/example_run.R") from the project root.
# Only data.table is needed.
source("simulation/simulate_child_register.R")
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

# Sparse first-diagnosis register, with no diagnoses after death/emigration.
adhd <- simulate_adhd(
  sample_size, administrative_censoring, population, latent_traits,
  deaths, emigrations, seed = 109L)

# Validation: throw an error on broken person/date links (measurement VALUE
# errors are intentional; do not assert that all BMI values are plausible).
validation <- validate_simulated_data(
  population, child_measurements, smoking, breastfeeding,
  adult_weight, emigrations, deaths, administrative_censoring,
  measurement_audit = child_result$audit,
  adult_selection_audit = adult_result$selection_audit,
  adhd = adhd)
print(validation)
