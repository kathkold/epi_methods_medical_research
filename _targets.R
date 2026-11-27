# Run from the top-level project directory:
# install.packages(c("data.table", "targets"))
# targets::tar_make()
# targets::tar_read(validation)
# All public teaching data are exported in data/students/.
# Instructor-only traits/audits are exported in data/instructor/.
#setwd("C:\\Users\\KSOE0413\\Documents\\GitHub\\epi_methods_medical_research")

library(targets)

tar_option_set(packages = "data.table", seed = 2026L)
source("simulate_child_register.R")

sample_size <- 50000L
administrative_censoring <- as.Date("2025-12-31")
survey_date <- as.Date("2025-06-30")

list(
  tar_target(iotf_file, "reference/iotf_cutoffs.csv", format = "file"),
  tar_target(event_rates_file, "reference/event_rates_teaching.csv", format = "file"),

  tar_target(population, simulate_population(
    sample_size = sample_size,
    administrative_censoring = administrative_censoring,
    seed = 101L)),

  # Instructor-only latent effects shared across measurements and adult BMI.
  tar_target(latent_traits, simulate_latent_traits(
    sample_size = sample_size, administrative_censoring = administrative_censoring,
    population = population, seed = 102L)),

  # Draw candidate exit times, then retain only the FIRST event:
  # * a domestic death preceding emigration keeps the death, not emigration;
  # * emigration preceding death keeps emigration, not a domestic death.
  # Keeping the raw candidate target avoids a circular dependency.
  tar_target(emigration_candidates, simulate_emigrations(
    sample_size = sample_size, administrative_censoring = administrative_censoring,
    population = population, event_rates_file = event_rates_file, seed = 103L)),

  tar_target(deaths, simulate_deaths(
    sample_size = sample_size, administrative_censoring = administrative_censoring,
    population = population, emigrations = emigration_candidates,
    event_rates_file = event_rates_file, seed = 104L)),

  tar_target(emigrations, finalize_emigrations(
    emigration_candidates = emigration_candidates, deaths = deaths)),

  # One generation function; return_details=TRUE keeps a separate teacher audit.
  tar_target(child_measurement_result, simulate_child_measurements(
    sample_size = sample_size, administrative_censoring = administrative_censoring,
    population = population, latent_traits = latent_traits,
    deaths = deaths, emigrations = emigrations,
    iotf_reference_file = iotf_file,
    return_details = TRUE, seed = 105L)),
  tar_target(child_measurements, child_measurement_result$observed),
  tar_target(measurement_audit, child_measurement_result$audit),

  tar_target(smoking, simulate_smoking(
    sample_size = sample_size, administrative_censoring = administrative_censoring,
    population = population, deaths = deaths, emigrations = emigrations,
    seed = 106L)),

  tar_target(breastfeeding, simulate_breastfeeding(
    sample_size = sample_size, administrative_censoring = administrative_censoring,
    population = population, deaths = deaths, emigrations = emigrations,
    seed = 107L)),

  tar_target(adult_weight_result, simulate_adult_weight(
    sample_size = sample_size, administrative_censoring = administrative_censoring,
    population = population, latent_traits = latent_traits,
    child_measurements = child_measurements,
    deaths = deaths, emigrations = emigrations,
    survey_date = survey_date,
    selected = .80,
    # Each TRUE term increases the relative chance of *not* being selected.
    reason_not_selected = ~ I(bmi < 25) + I(sex == "M") +
      I(healthcare_need == 0),
    selection_strength = 1,
    return_details = TRUE,
    seed = 108L)),
  tar_target(adult_weight, adult_weight_result$observed),
  tar_target(adult_selection_audit, adult_weight_result$selection_audit),

  # First hospital-recorded ADHD diagnosis. Uses shared latent characteristics
  # but creates a separate sparse outcome register for students.
  tar_target(adhd, simulate_adhd(
    sample_size = sample_size, administrative_censoring = administrative_censoring,
    population = population, latent_traits = latent_traits,
    deaths = deaths, emigrations = emigrations, seed = 109L)),

  tar_target(validation, validate_simulated_data(
    population = population, child_measurements = child_measurements,
    smoking = smoking, breastfeeding = breastfeeding,
    adult_weight = adult_weight, deaths = deaths, emigrations = emigrations,
    administrative_censoring = administrative_censoring,
    measurement_audit = measurement_audit,
    adult_selection_audit = adult_selection_audit,
    adhd = adhd)),

  # Explicit file targets: only the generated CSV/RDS files are shared.
  tar_target(student_files, {
    datasets <- list(
      population = population, child_measurements = child_measurements,
      smoking = smoking, breastfeeding = breastfeeding,
      adult_weight = adult_weight, deaths = deaths, emigrations = emigrations,
      adhd = adhd
    )
    unlist(lapply(names(datasets), function(nm) {
      write_simulated_dataset(datasets[[nm]], nm, "data/students")
    }), use.names = FALSE)
  }, format = "file"),

  tar_target(instructor_files, {
    dir.create("data/instructor", showWarnings = FALSE, recursive = TRUE)
    saveRDS(latent_traits, "data/instructor/latent_traits.rds")
    saveRDS(measurement_audit, "data/instructor/measurement_audit.rds")
    saveRDS(adult_selection_audit, "data/instructor/adult_selection_audit.rds")
    data.table::fwrite(validation, "data/instructor/validation_summary.csv")
    c("data/instructor/latent_traits.rds",
      "data/instructor/measurement_audit.rds",
      "data/instructor/adult_selection_audit.rds",
      "data/instructor/validation_summary.csv")
  }, format = "file")
)
