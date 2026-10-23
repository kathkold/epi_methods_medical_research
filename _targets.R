# Copy to _targets.R and run targets::tar_make() from this project folder.
# install.packages(c("data.table", "targets"))
library(targets)
tar_option_set(packages = c("data.table"))
source("simulate_child_register.R")

list(
  # File target means updated IOTF reference values invalidate the simulation.
  tar_target(iotf_reference, "reference/iotf_cutoffs.csv", format = "file"),
  tar_target(registers, simulate_child_register(
    n = 20000L, seed = 2026L, iotf_reference_file = iotf_reference
  )),
  tar_target(validation, validate_child_register(registers, verbose = FALSE)),
  tar_target(population, registers$population),
  tar_target(child_measurements, registers$child_measurements),
  tar_target(adult_weight, registers$adult_weight),
  tar_target(deaths, registers$deaths),
  tar_target(emigrations, registers$emigrations),
  tar_target(
    adolescent_bmi,
    {
      g <- copy(child_measurements)
      g[, age_years := as.numeric(DATE - FOEDSELSDATO) / 365.25]
      g[, adolescent_bmi := (VAEGT_GRAM / 1000) / (HOEJDE_CM / 100)^2]
      # Example broad plausibility filters for student exercises, NOT a
      # validated clinical cleaning protocol.
      g <- g[age_years >= 12 & age_years < 18 &
               HOEJDE_CM >= 100 & HOEJDE_CM <= 220 &
               VAEGT_GRAM >= 20000 & VAEGT_GRAM <= 200000 &
               adolescent_bmi >= 10 & adolescent_bmi <= 60]
      g[, distance_to_15 := abs(age_years - 15)]
      setorder(g, cpr, distance_to_15, DATE)
      g[, .SD[1L], by = cpr][, .(cpr, adolescent_bmi)]
    }
  ),
  tar_target(
    adolescent_adult,
    {
      m <- merge(adolescent_bmi, adult_weight[, .(cpr, bmi)], by = "cpr")
      merge(m, population[, .(cpr, sex)], by = "cpr")
    }
  ),
  tar_target(adult_bmi_model, lm(bmi ~ adolescent_bmi + sex, data = adolescent_adult)),
  tar_target(
    student_exports,
    {
      write_child_register(registers, directory = "data/synthetic",
                           include_instructor = FALSE)
      list.files("data/synthetic", pattern = "[.](csv|rds)$",
                 full.names = TRUE)
    },
    format = "file"
  )
)
