# Run from the project directory containing simulate_child_register.R.
# install.packages("data.table")
source("simulate_child_register.R")
library(data.table)

sim <- simulate_child_register(n = 20000L, seed = 2026L)
validate_child_register(sim)
write_child_register(sim, directory = "data/synthetic")

# Explore the simulated registers.
print(data.table(
  register = c("population", "child_measurements", "adult_weight",
               "emigrations", "deaths"),
  rows = c(nrow(sim$population), nrow(sim$child_measurements),
           nrow(sim$adult_weight), nrow(sim$emigrations), nrow(sim$deaths))
))

# Student-style data cleaning and descriptive analysis.
g <- copy(sim$child_measurements)
g[, age_years := as.numeric(DATE - FOEDSELSDATO) / 365.25]
g[, bmi := (VAEGT_GRAM / 1000) / (HOEJDE_CM / 100)^2]
# Restrict to a plausible adult-adolescent measurement range for this example.
# These are teaching filters, NOT validated clinical cleaning rules.
g <- g[HOEJDE_CM >= 100 & HOEJDE_CM <= 220 &
         VAEGT_GRAM >= 20000 & VAEGT_GRAM <= 200000 &
         bmi >= 10 & bmi <= 60]
print(g[age_years >= 12 & age_years < 18, .(
  n = .N, mean_bmi = mean(bmi)
), by = .(KOENSNAVN, age_group = floor(age_years))][order(KOENSNAVN, age_group)])

# Regression example: adolescent BMI (~12-17 years) and BMI near age 25.
# An age-6 to age-25 link is not observable with a 2009-2025 register window.
adolescent <- copy(g[age_years >= 12 & age_years < 18])
adolescent[, distance_to_15 := abs(age_years - 15)]
setorder(adolescent, cpr, distance_to_15, DATE)
adolescent <- adolescent[, .SD[1L], by = cpr][,
  .(cpr, adolescent_bmi = bmi)]
linked <- merge(adolescent, sim$adult_weight[, .(cpr, adult_bmi = bmi)],
                by = "cpr")
linked <- merge(linked, sim$population[, .(cpr, sex)], by = "cpr")
print(nrow(linked))
if (nrow(linked) >= 10L) {
  fit <- lm(adult_bmi ~ adolescent_bmi + sex, data = linked)
  print(summary(fit))
}
