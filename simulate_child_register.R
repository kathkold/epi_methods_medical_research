# Synthetic Danish-style child register datasets for teaching (NOT real CPR data).
# R >= 4.1; dependency: data.table. No network access is needed to simulate.
# Source this script from the package root: source("simulate_child_register.R")
#
# Data sources and modeling references are documented in README.md.
# All register functions accept sample_size and administrative_censoring.
# IMPORTANT: functions share the SAME population; never independently draw
# sample_size children in each register or their CPRs would not be linkable.

if (!requireNamespace("data.table", quietly = TRUE)) {
  stop("Please install data.table: install.packages('data.table')")
}

# ------------------------------ Internal helpers ---------------------------

.assert_inputs <- function(sample_size, administrative_censoring, population = NULL) {
  if (length(sample_size) != 1L || is.na(sample_size) ||
      !is.numeric(sample_size) || sample_size < 1L ||
      sample_size != as.integer(sample_size)) {
    stop("sample_size must be a positive integer")
  }
  if (!inherits(administrative_censoring, "Date") ||
      length(administrative_censoring) != 1L ||
      is.na(administrative_censoring)) {
    stop("administrative_censoring must be a single Date")
  }
  if (!is.null(population)) {
    if (!data.table::is.data.table(population) && !is.data.frame(population)) {
      stop("population must be a data.frame or data.table")
    }
    if (!all(c("cpr", "birth_date", "sex", "municipality", "region") %in%
             names(population))) stop("Required population columns are missing")
    if (nrow(population) != sample_size) {
      stop("sample_size must equal nrow(population), so CPRs remain linked")
    }
    if (anyDuplicated(population$cpr)) stop("CPRs in population must be unique")
    if (any(population$birth_date > administrative_censoring)) {
      stop("Population contains births after administrative_censoring")
    }
  }
  invisible(TRUE)
}

.read_rates <- function(path) {
  if (!file.exists(path)) stop("Rate reference file does not exist: ", path)
  x <- data.table::fread(path)
  expected <- c("age_from", "age_to", "death_female", "death_male",
                "emigration_female", "emigration_male")
  if (!all(expected %in% names(x))) stop("Rate reference file has missing columns")
  data.table::setorder(x, age_from)
  if (any(x$age_to <= x$age_from) ||
      any(head(x$age_to, -1L) != tail(x$age_from, -1L)) ||
      x$age_from[1L] != 0 || any(as.matrix(x[, ..expected]) < 0)) {
    stop("Invalid/noncontiguous age intervals or negative event rates")
  }
  x
}

# Simulate event age from a piecewise-constant hazard (in years^-1).
# Rates are sex-specific. For rates = 0, event time is Inf, not a forced event.
.draw_event_age <- function(age_from, age_to, annual_rate, multiplier) {
  n <- length(multiplier)
  remaining_hazard <- stats::rexp(n)
  event_age <- rep(Inf, n)
  for (j in seq_along(age_from)) {
    at_risk <- which(is.infinite(event_age))
    if (!length(at_risk)) break
    rate <- annual_rate[j] * multiplier[at_risk]
    interval <- age_to[j] - age_from[j]
    crossed <- rate > 0 & remaining_hazard[at_risk] <= rate * interval
    if (any(crossed)) {
      ii <- at_risk[crossed]
      event_age[ii] <- age_from[j] + remaining_hazard[ii] / rate[crossed]
    }
    if (any(!crossed)) {
      ii <- at_risk[!crossed]
      remaining_hazard[ii] <- remaining_hazard[ii] - rate[!crossed] * interval
    }
  }
  event_age
}

# Dates from age in years; any resulting date above the study cutoff is lost.
.age_to_date <- function(birth_date, ages, administrative_censoring) {
  ans <- rep(as.Date(NA), length(ages))
  idx <- which(is.finite(ages))
  if (length(idx)) {
    ans[idx] <- birth_date[idx] + as.integer(round(ages[idx] * 365.2425))
  }
  ans[!is.na(ans) & ans > administrative_censoring] <- as.Date(NA)
  ans
}

# Exact completed years and months by calendar components; time-in-years for
# continuous growth is days / 365.2425, not a completed-year calculation.
.completed_years <- function(dob, when) {
  as.integer(format(when, "%Y")) - as.integer(format(dob, "%Y")) -
    as.integer(format(when, "%m%d") < format(dob, "%m%d"))
}
.completed_months <- function(dob, when) {
  12L * (as.integer(format(when, "%Y")) - as.integer(format(dob, "%Y"))) +
    as.integer(format(when, "%m")) - as.integer(format(dob, "%m")) -
    as.integer(as.integer(format(when, "%d")) <
               as.integer(format(dob, "%d")))
}

# Add event dates to population and find first domestic observation exit.
# For a single-emigration teaching model there is no subsequent immigration.
.with_vitals <- function(population, deaths, emigrations,
                         administrative_censoring) {
  p <- data.table::copy(data.table::as.data.table(population))
  p <- merge(p, data.table::as.data.table(deaths), by = "cpr", all.x = TRUE,
             sort = FALSE)
  p <- merge(p, data.table::as.data.table(emigrations), by = "cpr", all.x = TRUE,
             sort = FALSE)
  cap <- administrative_censoring + 1L
  p[, last_possible_date := pmin(
    data.table::fifelse(is.na(death_date), cap, death_date),
    data.table::fifelse(is.na(emigration_date), cap, emigration_date), cap
  )]
  p
}

# Common background columns from the historical child register.
.add_background <- function(dt) {
  dt[, `:=`(
    FOEDSELSDATO = birth_date,
    KOENSKODE = data.table::fifelse(sex == "M", 1L, 2L),
    KOENSNAVN = data.table::fifelse(sex == "M", "Boy", "Girl"),
    KOMMUNEKODE = municipality,
    KOMMUNENAVN = municipality_name,
    REGIONSKODE = region_code,
    REGIONSNAVN = region
  )]
  dt
}

# Illustrative mean curves; they are NOT normative height/BMI standards.
.growth_knots <- c(0, .1, .25, .5, 1, 2, 3, 4, 6, 8, 10, 12, 14, 16, 17, 18, 25, 35)
.mean_height_f <- c(49.1, 54.5, 59.5, 65.8, 74.1, 86.6, 95.0, 102.5,
                    115.5, 127.0, 138.0, 150.7, 160.3, 163.0, 163.5,
                    164.0, 164.5, 164.5)
.mean_height_m <- c(49.9, 55.3, 61.1, 67.6, 75.7, 87.8, 96.1, 103.4,
                    116.4, 128.0, 138.5, 149.5, 163.1, 173.0, 175.1,
                    176.5, 177.1, 177.1)
.mean_bmi_f <- c(13.5, 15.3, 16.8, 17.4, 17.2, 16.5, 16.0, 15.7,
                 15.6, 16.0, 16.9, 18.2, 19.6, 21.0, 21.5, 21.9, 23.6, 24.3)
.mean_bmi_m <- c(13.6, 15.4, 17.0, 17.7, 17.3, 16.6, 16.1, 15.9,
                 15.8, 16.2, 17.0, 18.3, 19.8, 21.1, 21.6, 22.0, 24.0, 24.7)

.sex_curve <- function(age, sex, male, female) {
  out <- rep(NA_real_, length(age))
  boys <- which(sex == "M" & !is.na(age))
  girls <- which(sex == "F" & !is.na(age))
  if (length(boys)) {
    out[boys] <- stats::approx(.growth_knots, male, xout = age[boys], rule = 2)$y
  }
  if (length(girls)) {
    out[girls] <- stats::approx(.growth_knots, female, xout = age[girls], rule = 2)$y
  }
  out
}

# Pubertal age warping is monotone for timing_shift in [-1.7, 1.7].
# Thus the reference curve still grows with age while timing varies.
.height_at_age <- function(age, sex, height_z, timing_shift) {
  phase <- pmin(1, pmax(0, (age - 8) / 10))
  pubertal_warp <- timing_shift * sin(pi * phase)
  warped_age <- pmax(0, age + pubertal_warp)
  reference <- .sex_curve(warped_age, sex, .mean_height_m, .mean_height_f)
  sd_cm <- stats::approx(c(0, 1, 6, 12, 18, 25),
                         c(1.8, 2.8, 4.4, 5.6, 6.4, 6.7),
                         xout = age, rule = 2)$y
  pmax(40, reference + sd_cm * height_z)
}

# BMI rises in late infancy, falls towards an age-5/6 adiposity rebound,
# and then increases. Individual z-components induce persistent correlation.
.bmi_at_age <- function(age, sex, bmi_stable_z, early_z, adolescent_z,
                        adult_lifestyle_z = 0) {
  reference <- .sex_curve(age, sex, .mean_bmi_m, .mean_bmi_f)
  sd_bmi <- stats::approx(c(0, 1, 2, 6, 10, 14, 18, 25, 35),
                          c(.9, 1.1, 1.2, 1.65, 2.0, 2.5, 3.2, 4.0, 4.2),
                          xout = age, rule = 2)$y
  z <- .72 * bmi_stable_z + .32 * early_z * exp(-age / 4) +
    .30 * adolescent_z * stats::plogis((age - 9) / 2) +
    .50 * adult_lifestyle_z * stats::plogis((age - 19) / 1.8)
  pmax(10.5, reference + sd_bmi * z)
}

.read_iotf <- function(path) {
  if (!file.exists(path)) stop("IOTF file not found: ", path)
  x <- data.table::fread(path)
  if (!all(c("sex", "age_years", "underweight", "overweight", "obesity") %in%
           names(x))) stop("Invalid IOTF reference columns")
  if (nrow(x) != 66L || any(!x$sex %in% c("F", "M")) ||
      any(x$underweight >= x$overweight) || any(x$overweight >= x$obesity)) {
    stop("IOTF reference must cover sex by half-year age from 2 to 18")
  }
  data.table::setorder(x, sex, age_years)
  for (s in c("F", "M")) {
    if (!isTRUE(all.equal(x[sex == s, age_years], seq(2, 18, .5)))) {
      stop("IOTF ages must be 2, 2.5, ..., 18 for each sex")
    }
  }
  x
}

.classify_iotf <- function(bmi, age, sex, reference) {
  code <- rep(NA_integer_, length(bmi))
  eligible <- is.finite(bmi) & is.finite(age) & age >= 2 & age < 18
  for (s in c("F", "M")) {
    ii <- which(eligible & sex == s)
    if (!length(ii)) next
    ref <- reference[sex == s]
    cut1 <- stats::approx(ref$age_years, ref$underweight, xout = age[ii])$y
    cut2 <- stats::approx(ref$age_years, ref$overweight, xout = age[ii])$y
    cut3 <- stats::approx(ref$age_years, ref$obesity, xout = age[ii])$y
    code[ii] <- 1L + (bmi[ii] >= cut1) + (bmi[ii] >= cut2) + (bmi[ii] >= cut3)
  }
  labels <- c("Underweight", "Normal weight", "Overweight", "Obesity")
  list(code = code, label = labels[code])
}

# ------------------------------- Population --------------------------------

simulate_population <- function(
    sample_size = 50000L,
    administrative_censoring = as.Date("2025-12-31"),
    birth_years = 1995:2025,
    seed = 11L) {

  .assert_inputs(sample_size, administrative_censoring)
  if (!length(birth_years) || any(birth_years < 1900) ||
      any(birth_years > as.integer(format(administrative_censoring, "%Y")))) {
    stop("birth_years must fall before administrative_censoring")
  }
  set.seed(seed)
  n <- as.integer(sample_size)
  yrs <- sample(birth_years, n, replace = TRUE)
  jan1 <- as.Date(sprintf("%04d-01-01", yrs))
  next_jan1 <- as.Date(sprintf("%04d-01-01", yrs + 1L))
  dob <- jan1 + as.integer(floor(stats::runif(n) * as.numeric(next_jan1 - jan1)))
  # For a censoring date before Dec 31, remove the small number born after it.
  # Sample replacement from existing pre-cutoff dates to preserve sample size.
  late <- which(dob > administrative_censoring)
  if (length(late)) {
    valid <- which(dob <= administrative_censoring)
    if (!length(valid)) stop("No sampled births on or before cutoff")
    dob[late] <- sample(dob[valid], length(late), replace = TRUE)
  }

  # Twenty-five fictional municipalities across the five Danish regions.
  # Their codes begin with 'S', and MUST NOT be mistaken for real municipality
  # identifiers. The region names (not the municipality codes) are real.
  municipalities <- sprintf("S%03d", 1:25)
  names_by_region <- c("Capital Region", "Region Zealand", "Region of Southern Denmark",
                       "Central Denmark Region", "North Denmark Region")
  region_codes <- c("1084", "1085", "1083", "1082", "1081")
  muni <- sample.int(25L, n, replace = TRUE,
                     prob = rep(c(.26, .18, .24, .22, .10), each = 5L))
  ridx <- (muni - 1L) %/% 5L + 1L
  data.table::data.table(
    cpr = sprintf("SIM%09d", seq_len(n)),  # never a valid, identifiable CPR
    birth_date = dob,
    sex = sample(c("F", "M"), n, replace = TRUE, prob = c(.487, .513)),
    municipality = municipalities[muni],
    municipality_name = sprintf("Synthetic municipality %02d", muni),
    region = names_by_region[ridx],
    region_code = region_codes[ridx]
  )
}

# Instructor-only random traits. Reused by the child and adult generators.
# This is NOT a student dataset: do not export it to the public student folder.
simulate_latent_traits <- function(
    sample_size,
    administrative_censoring = as.Date("2025-12-31"),
    population,
    seed = 12L) {
  .assert_inputs(sample_size, administrative_censoring, population)
  set.seed(seed)
  n <- nrow(population)
  # Household background drives moderate shared dependence between household
  # tobacco exposure, BMI, and subsequent healthcare need, without pretending
  # that these latent quantities are observed register variables.
  socioeconomic_z <- stats::rnorm(n)
  bmi_stable_z <- .15 * socioeconomic_z + stats::rnorm(n)
  adult_lifestyle_z <- .25 * socioeconomic_z + stats::rnorm(n)
  data.table::data.table(
    cpr = population$cpr,
    socioeconomic_z = socioeconomic_z,
    height_z = stats::rnorm(n),
    bmi_stable_z = bmi_stable_z,
    early_z = stats::rnorm(n),
    adolescent_z = stats::rnorm(n),
    timing_shift = pmax(-1.7, pmin(1.7, stats::rnorm(n, sd = .8))),
    adult_lifestyle_z = adult_lifestyle_z,
    adult_random_change = stats::rnorm(n, sd = 2.1),
    healthcare_need = as.integer(stats::runif(n) < stats::plogis(
      -1.4 + .45 * bmi_stable_z + .20 * socioeconomic_z))
  )
}

# ------------------------------- Vital events ------------------------------

simulate_emigrations <- function(
    sample_size,
    administrative_censoring = as.Date("2025-12-31"),
    population,
    event_rates_file = "reference/event_rates_teaching.csv",
    rate_multiplier = 1,
    seed = 21L) {
  .assert_inputs(sample_size, administrative_censoring, population)
  if (!is.numeric(rate_multiplier) || length(rate_multiplier) != 1L ||
      !is.finite(rate_multiplier) || rate_multiplier < 0) {
    stop("rate_multiplier must be >= 0")
  }
  rate <- .read_rates(event_rates_file)
  set.seed(seed)
  p <- data.table::as.data.table(population)
  ages <- rep(Inf, nrow(p))
  for (s in c("F", "M")) {
    ii <- which(p$sex == s)
    r <- if (s == "F") rate$emigration_female else rate$emigration_male
    ages[ii] <- .draw_event_age(rate$age_from, rate$age_to, r,
                                rep(rate_multiplier, length(ii)))
  }
  dates <- .age_to_date(p$birth_date, ages, administrative_censoring)
  out <- data.table::data.table(cpr = p$cpr, emigration_date = dates)
  out[!is.na(emigration_date)]
}

simulate_deaths <- function(
    sample_size,
    administrative_censoring = as.Date("2025-12-31"),
    population,
    emigrations,
    event_rates_file = "reference/event_rates_teaching.csv",
    rate_multiplier = 1,
    seed = 22L) {
  .assert_inputs(sample_size, administrative_censoring, population)
  if (!is.numeric(rate_multiplier) || length(rate_multiplier) != 1L ||
      !is.finite(rate_multiplier) || rate_multiplier < 0) {
    stop("rate_multiplier must be >= 0")
  }
  rate <- .read_rates(event_rates_file)
  set.seed(seed)
  p <- data.table::copy(data.table::as.data.table(population))
  ages <- rep(Inf, nrow(p))
  for (s in c("F", "M")) {
    ii <- which(p$sex == s)
    r <- if (s == "F") rate$death_female else rate$death_male
    ages[ii] <- .draw_event_age(rate$age_from, rate$age_to, r,
                                rep(rate_multiplier, length(ii)))
  }
  p[, death_date := .age_to_date(birth_date, ages, administrative_censoring)]
  if (nrow(emigrations)) {
    p <- merge(p, data.table::as.data.table(emigrations), by = "cpr",
               all.x = TRUE, sort = FALSE)
    # One permanent emigration; death after emigration is not observed in DK.
    p[!is.na(emigration_date) & !is.na(death_date) &
        death_date >= emigration_date, death_date := as.Date(NA)]
  }
  p[!is.na(death_date), .(cpr, death_date)]
}

# -------------------------- Competing-event cleanup -------------------------

# The two candidate event times represent competing FIRST exits from the
# resident/alive population. simulate_deaths() keeps a domestic death only if
# it occurs BEFORE the provisional emigration date. Here we discard the
# converse candidates: emigrations scheduled AFTER an observed death.
# Without this reconciliation, the same person could have a death followed by
# emigration, even though there is no return migration in the teaching model.
finalize_emigrations <- function(emigration_candidates, deaths) {
  e <- data.table::copy(data.table::as.data.table(emigration_candidates))
  d <- data.table::as.data.table(deaths)
  if (!all(c("cpr", "emigration_date") %in% names(e)) ||
      !all(c("cpr", "death_date") %in% names(d))) {
    stop("Expected (cpr, emigration_date) and (cpr, death_date) data tables")
  }
  if (anyDuplicated(e$cpr) || anyDuplicated(d$cpr)) {
    stop("Expected at most one candidate emigration/death per person")
  }
  if (!nrow(e) || !nrow(d)) return(e)

  both <- merge(e, d, by = "cpr", sort = FALSE)
  # A domestic death on/after emigration must already have been censored by
  # simulate_deaths(..., emigrations = emigration_candidates). Failing here
  # catches use of a mismatched candidate set.
  if (nrow(both) && any(both$death_date >= both$emigration_date)) {
    stop("Domestic death on/after emigration: pass the SAME candidate ",
         "emigrations to simulate_deaths() and finalize_emigrations()")
  }
  # Every candidate also present in observed deaths has a death BEFORE its
  # emigration date. Keep those persons only in the deaths dataset.
  e[!cpr %in% d$cpr]
}

# -------------------------- Childhood measurements -------------------------

simulate_child_measurements <- function(
    sample_size,
    administrative_censoring = as.Date("2025-12-31"),
    population,
    latent_traits,
    deaths,
    emigrations,
    iotf_reference_file = "reference/iotf_cutoffs.csv",
    register_start = as.Date("2009-01-01"),
    error_rate = .006,
    missing_rate = .004,
    duplicate_rate = .008,
    category_error_rate = .002,
    return_details = FALSE,
    seed = 31L) {

  .assert_inputs(sample_size, administrative_censoring, population)
  if (register_start > administrative_censoring) stop("register_start after cutoff")
  for (r in c(error_rate, missing_rate, duplicate_rate, category_error_rate)) {
    if (!is.finite(r) || r < 0 || r >= 1) stop("Error rates must be in [0,1)")
  }
  set.seed(seed)
  reference <- .read_iotf(iotf_reference_file)
  p <- .with_vitals(population, deaths, emigrations, administrative_censoring)
  p <- merge(p, data.table::as.data.table(latent_traits), by = "cpr",
             all.x = TRUE, sort = FALSE)
  if (anyNA(p$height_z) || anyNA(p$bmi_stable_z)) {
    stop("Each person must have instructor-only latent growth traits")
  }

  # Opportunities for routine visits, not guaranteed to be reported.
  # 0-1 home health visits, 1-5 GP visits (voluntary reporting), school entry,
  # mid-school, and last part of compulsory schooling (Andersen et al. 2023).
  schedule <- data.table::data.table(
    visit = 1:13,
    target_age = c(.08, .24, .43, .70, .96, 1.6, 2.3, 3.4, 4.7,
                   5.8, 9.5, 14.6, 16.4),
    jitter_years = c(.035, .055, .075, .08, .10, .14, .22, .27, .35,
                     .5, 1.1, 1.1, .5),
    base_capture = c(.83, .86, .83, .76, .72, .45, .43, .38, .34,
                     .87, .70, .83, .26),
    MEASUREMENT_SETTING = c(rep("Health nurse", 5L), rep("GP/health nurse", 4L),
                            rep("School nurse", 4L))
  )
  opportunities <- data.table::CJ(cpr = p$cpr, visit = schedule$visit)
  opportunities <- merge(opportunities, schedule, by = "visit", sort = FALSE)
  opportunities <- merge(opportunities, p, by = "cpr", sort = FALSE)
  opportunities[, age_y := pmax(.012,
                  target_age + stats::runif(.N, -1, 1) * jitter_years)]
  opportunities[, DATE := birth_date + as.integer(round(age_y * 365.2425))]
  opportunities <- opportunities[
    DATE >= register_start & DATE <= administrative_censoring &
    DATE > birth_date & age_y < 18 & DATE < last_possible_date
  ]

  # Incompleteness: municipality-specific differences, lower 2009-2011
  # completeness and a decline after 2017, combined with occasional children
  # who never enter the observed measurement file.
  # These are teaching mechanisms, not estimated effects for municipalities.
  muni_codes <- sort(unique(population$municipality))
  municipality_factor <- stats::runif(length(muni_codes), .80, 1.10)
  if (length(municipality_factor) >= 3L) municipality_factor[3L] <- .56
  names(municipality_factor) <- muni_codes
  ever_reported <- data.table::data.table(
    cpr = p$cpr, eligible_capture = stats::runif(nrow(p)) < .96
  )
  opportunities <- merge(opportunities, ever_reported, by = "cpr", sort = FALSE)
  opportunities[, calendar_year := as.integer(format(DATE, "%Y"))]
  opportunities[, calendar_factor := data.table::fcase(
    calendar_year < 2012L, .42,
    calendar_year <= 2017L, 1.0,
    default = .78
  )]
  opportunities[, probability_recorded := pmin(.99,
    base_capture * calendar_factor * municipality_factor[municipality] *
      exp(-.05 * socioeconomic_z))]
  observed <- opportunities[eligible_capture &
                            stats::runif(.N) < probability_recorded]

  # Continuous growth model: sex-specific mean + persistent person-specific
  # size/BMI trajectory + individual puberty timing. Then measured values are
  # rounded similarly to the actual register (0.5 cm, grams for weight).
  observed[, true_height_cm := .height_at_age(
    age_y, sex, height_z, timing_shift)]
  observed[, true_bmi := .bmi_at_age(
    age_y, sex, bmi_stable_z, early_z, adolescent_z)]
  observed[, true_weight_kg := true_bmi * (true_height_cm / 100)^2]
  observed[, HOEJDE_CM := round((true_height_cm +
                  stats::rnorm(.N, sd = .18)) * 2) / 2]
  observed[, VAEGT_GRAM := as.integer(round(
    (true_weight_kg + stats::rnorm(.N, sd = .06)) * 1000 / 10) * 10)]
  observed[, bmi_clean := (VAEGT_GRAM / 1000) / (HOEJDE_CM / 100)^2]
  classification <- .classify_iotf(observed$bmi_clean, observed$age_y,
                                   observed$sex, reference)
  observed[, `:=`(
    BMIKATEGORIKODE = classification$code,
    BMIKATEGORINAVN = classification$label,
    OPRETTELSESDATO = pmin(DATE + as.integer(pmin(120,
      stats::rexp(.N, rate = 1 / 14))), administrative_censoring)
  )]
  .add_background(observed)
  observed[, ALDER_AAR := .completed_years(FOEDSELSDATO, DATE)]
  observed[, ALDER_MAANED := .completed_months(FOEDSELSDATO, DATE)]
  data.table::setorder(observed, cpr, DATE, visit)
  observed[, source_record_id := seq_len(.N)]

  public_columns <- c("cpr", "DATE", "OPRETTELSESDATO", "FOEDSELSDATO",
    "ALDER_AAR", "ALDER_MAANED", "KOENSKODE", "KOENSNAVN",
    "KOMMUNEKODE", "KOMMUNENAVN", "REGIONSKODE", "REGIONSNAVN",
    "VAEGT_GRAM", "HOEJDE_CM", "BMIKATEGORIKODE", "BMIKATEGORINAVN",
    "MEASUREMENT_SETTING")
  teacher_columns <- c(public_columns, "source_record_id", "true_height_cm",
                       "true_weight_kg", "true_bmi")
  records <- observed[, ..teacher_columns]
  records[, `:=`(height_error = "none", weight_error = "none",
                 missing_height = FALSE, missing_weight = FALSE,
                 category_error = FALSE, is_duplicate = FALSE)]

  # Add deliberately flawed *recorded* values while retaining internally
  # coherent underlying trajectories. Exact records and category mismatches
  # are intentional exercises; event dates are NEVER corrupted.
  nr <- nrow(records)
  if (nr) {
    nb <- min(nr, round(nr * error_rate))
    if (nb > 0L) {
      idx <- sample.int(nr, nb)
      kind <- sample(c("height_x10", "height_div10", "weight_x10",
                       "weight_div10", "copy_height_to_weight",
                       "height_minus_12cm"), nb, replace = TRUE)
      for (k in unique(kind)) {
        ii <- idx[kind == k]
        if (k == "height_x10") {
          records[ii, `:=`(HOEJDE_CM = HOEJDE_CM * 10, height_error = k)]
        } else if (k == "height_div10") {
          records[ii, `:=`(HOEJDE_CM = HOEJDE_CM / 10, height_error = k)]
        } else if (k == "weight_x10") {
          records[ii, `:=`(VAEGT_GRAM = as.integer(VAEGT_GRAM * 10),
                          weight_error = k)]
        } else if (k == "weight_div10") {
          records[ii, `:=`(VAEGT_GRAM = as.integer(round(VAEGT_GRAM / 10)),
                          weight_error = k)]
        } else if (k == "copy_height_to_weight") {
          records[ii, `:=`(VAEGT_GRAM = as.integer(round(HOEJDE_CM)),
                          weight_error = k)]
        } else if (k == "height_minus_12cm") {
          records[ii, `:=`(HOEJDE_CM = HOEJDE_CM - 12,
                          height_error = k)]
        }
      }
    }
    m <- min(nr, round(nr * missing_rate))
    if (m > 0L) {
      records[sample.int(nr, m), `:=`(HOEJDE_CM = NA_real_,
                                      missing_height = TRUE)]
      records[sample.int(nr, m), `:=`(VAEGT_GRAM = NA_integer_,
                                      missing_weight = TRUE)]
    }
    bad_categories <- which(!is.na(records$BMIKATEGORIKODE))
    ncat <- min(length(bad_categories), round(nr * category_error_rate))
    if (ncat > 0L) {
      ii <- sample(bad_categories, ncat)
      new_code <- (records$BMIKATEGORIKODE[ii] %% 4L) + 1L
      records[ii, `:=`(BMIKATEGORIKODE = new_code,
        BMIKATEGORINAVN = c("Underweight", "Normal weight", "Overweight",
                            "Obesity")[new_code], category_error = TRUE)]
    }
    nd <- min(nr, round(nr * duplicate_rate))
    if (nd > 0L) {
      extra <- data.table::copy(records[sample.int(nr, nd)])
      extra[, is_duplicate := TRUE]
      records <- data.table::rbindlist(list(records, extra), use.names = TRUE)
    }
  }

  data.table::setorder(records, cpr, DATE, source_record_id, is_duplicate)
  student <- records[, ..public_columns]
  if (!return_details) return(student)

  audit <- records[, .(
    student_row_number = seq_len(.N), cpr, DATE, source_record_id,
    is_duplicate, height_error, weight_error, missing_height,
    missing_weight, category_error, true_height_cm, true_weight_kg, true_bmi
  )]
  list(observed = student, audit = audit)
}

# ---------------------------- Smoking at home ------------------------------

simulate_smoking <- function(
    sample_size,
    administrative_censoring = as.Date("2025-12-31"),
    population,
    deaths,
    emigrations,
    register_start = as.Date("2009-01-01"),
    seed = 41L) {
  .assert_inputs(sample_size, administrative_censoring, population)
  set.seed(seed)
  p <- .with_vitals(population, deaths, emigrations, administrative_censoring)
  p[, DATE := birth_date + sample(30:300, .N, replace = TRUE)]
  p[, birth_year := as.integer(format(birth_date, "%Y"))]
  p <- p[DATE >= register_start & DATE <= administrative_censoring &
         DATE < last_possible_date]
  p[, probability_reported := data.table::fcase(
    birth_year < 2012L, .21,
    birth_year == 2012L, .60,
    birth_year <= 2017L, .82,
    default = .69
  )]
  p <- p[stats::runif(.N) < probability_reported]
  # Historical paper code mapping: 0=yes passive exposure; 1=no; 2=unknown.
  p[, PASSIVRYGNINGKODE := sample(0:2, .N, replace = TRUE,
                                  prob = c(.021, .401, .578))]
  p[, PASSIVRYGNINGNAVN := c("Exposed", "Not exposed", "Unknown")
    [PASSIVRYGNINGKODE + 1L]]
  .add_background(p)
  data.table::setorder(p, cpr)
  p[, .(cpr, DATE, FOEDSELSDATO, KOENSKODE, KOENSNAVN,
        KOMMUNEKODE, KOMMUNENAVN, REGIONSKODE, REGIONSNAVN,
        PASSIVRYGNINGKODE, PASSIVRYGNINGNAVN)]
}

# ----------------------- Exclusive breastfeeding ---------------------------

simulate_breastfeeding <- function(
    sample_size,
    administrative_censoring = as.Date("2025-12-31"),
    population,
    deaths,
    emigrations,
    register_start = as.Date("2009-01-01"),
    seed = 42L) {
  .assert_inputs(sample_size, administrative_censoring, population)
  set.seed(seed)
  p <- .with_vitals(population, deaths, emigrations, administrative_censoring)
  p[, birth_year := as.integer(format(birth_date, "%Y"))]
  p[, initiation := stats::runif(.N) < .87]
  # Median 126 days, approximate 49-165-day IQR by design. This is a
  # teaching approximation to the paper's reported distribution, not an
  # individual-level fitted empirical duration model.
  knots_p <- c(0, .25, .50, .75, 1)
  knots_days <- c(0, 49, 126, 165, 330)
  p[, VARIGHED_DAGE := as.integer(round(stats::approx(
    knots_p, knots_days, xout = stats::runif(.N))$y))]
  # The register occasionally contains duration=0 despite its definition.
  zero <- which(stats::runif(nrow(p)) < .015)
  if (length(zero)) p[zero, VARIGHED_DAGE := 0L]
  p[, DATOSTOPPET := birth_date + VARIGHED_DAGE]
  p <- p[initiation & DATOSTOPPET >= register_start &
         DATOSTOPPET <= administrative_censoring &
         DATOSTOPPET < last_possible_date]
  p[, probability_reported := data.table::fcase(
    birth_year < 2012L, .13,
    birth_year <= 2017L, .63,
    default = .58
  )]
  p <- p[stats::runif(.N) < probability_reported]
  .add_background(p)
  data.table::setorder(p, cpr)
  p[, .(cpr, FOEDSELSDATO, KOENSKODE, KOENSNAVN,
        KOMMUNEKODE, KOMMUNENAVN, REGIONSKODE, REGIONSNAVN,
        DATOSTOPPET, VARIGHED_DAGE)]
}

# ------------------------- Age-25 selective survey -------------------------

simulate_adult_weight <- function(
    sample_size,
    administrative_censoring = as.Date("2025-12-31"),
    population,
    latent_traits,
    child_measurements,
    deaths,
    emigrations,
    survey_date = as.Date("2025-06-30"),
    selected = .80,
    reason_not_selected = ~ I(bmi < 25) + I(sex == "M") +
                            I(healthcare_need == 0),
    selection_strength = 1,
    age_window = c(24.5, 25.5),
    return_details = FALSE,
    seed = 51L) {

  .assert_inputs(sample_size, administrative_censoring, population)
  if (!inherits(survey_date, "Date") || length(survey_date) != 1L ||
      is.na(survey_date) || survey_date > administrative_censoring) {
    stop("survey_date must be a Date not later than administrative_censoring")
  }
  if (!is.numeric(selected) || length(selected) != 1L ||
      is.na(selected) || selected < 0 || selected > 1) {
    stop("selected must be a fraction between 0 and 1")
  }
  if (!inherits(reason_not_selected, "formula") ||
      length(reason_not_selected) != 2L) {
    stop("reason_not_selected must be a ONE-SIDED formula, e.g. ~ I(bmi<25)")
  }
  if (!is.numeric(selection_strength) || length(selection_strength) != 1L ||
      !is.finite(selection_strength) || selection_strength < 0) {
    stop("selection_strength must be a finite nonnegative number")
  }
  if (length(age_window) != 2L || age_window[1L] >= age_window[2L] ||
      age_window[1L] < 0) stop("age_window must be two increasing ages")

  set.seed(seed)
  p <- .with_vitals(population, deaths, emigrations, administrative_censoring)
  p <- merge(p, data.table::as.data.table(latent_traits), by = "cpr",
             all.x = TRUE, sort = FALSE)
  p[, age_at_survey := as.numeric(survey_date - birth_date) / 365.2425]

  # Only persons who already have >=1 measurement in the child register,
  # are resident/alive on the survey date, and are approximately age 25.
  child_cprs <- unique(child_measurements$cpr)
  eligible <- p[cpr %in% child_cprs &
    age_at_survey >= age_window[1L] & age_at_survey < age_window[2L] &
    survey_date >= birth_date & survey_date < last_possible_date]

  if (!nrow(eligible)) {
    empty <- data.table::data.table(
      cpr = character(), measurement_date = as.Date(character()),
      weight_kg = numeric(), height_cm = numeric(), bmi = numeric(),
      weight_status = character())
    if (return_details) return(list(observed = empty,
                                    selection_audit = data.table::data.table()))
    return(empty)
  }

  # BMI at 25 inherits the childhood adiposity trajectory, but new lifestyle
  # processes, socio-environmental shocks and random BMI changes accumulate
  # after adolescence. These UNMEASURED variables are only in latent_traits.
  eligible[, true_height_cm := .height_at_age(
    age_at_survey, sex, height_z, timing_shift)]
  eligible[, bmi := pmax(15,
    .bmi_at_age(age_at_survey, sex, bmi_stable_z, early_z, adolescent_z,
                adult_lifestyle_z) + adult_random_change)]
  eligible[, adolescent_bmi := .bmi_at_age(15, sex, bmi_stable_z,
                                          early_z, adolescent_z)]

  # One-sided formula encodes predictors of NON-selection. Positive columns
  # imply higher nonselection; use I(-bmi), I(bmi<25), etc. to choose signs.
  # Standardize nonconstant model-matrix columns to allow mixed scales. Each
  # nonconstant term contributes equally, with magnitude selection_strength.
  x <- stats::model.matrix(reason_not_selected, data = eligible)
  x <- x[, colnames(x) != "(Intercept)", drop = FALSE]
  if (ncol(x)) {
    col_sd <- apply(x, 2L, stats::sd)
    retain <- is.finite(col_sd) & col_sd > 1e-8
    x <- x[, retain, drop = FALSE]
  }
  if (ncol(x)) {
    for (j in seq_len(ncol(x))) {
      x[, j] <- (x[, j] - mean(x[, j])) / stats::sd(x[, j])
    }
    nonselection_score <- rowMeans(x)
  } else {
    nonselection_score <- rep(0, nrow(eligible))
  }
  if (any(!is.finite(nonselection_score))) {
    stop("reason_not_selected produced nonfinite predictions")
  }
  weights <- exp(pmax(-12, pmin(12,
    -selection_strength * nonselection_score)))
  n_to_select <- as.integer(round(nrow(eligible) * selected))
  eligible[, was_selected := FALSE]
  if (n_to_select > 0L) {
    ii <- sample.int(nrow(eligible), n_to_select, replace = FALSE, prob = weights)
    eligible[ii, was_selected := TRUE]
  }

  # Only selected persons have a recorded weight and height. The student
  # dataset does not contain healthcare_need or unmeasured change variables.
  enrolled <- eligible[was_selected == TRUE]
  enrolled[, height_cm := round((true_height_cm +
                       stats::rnorm(.N, sd = .25)) * 2) / 2]
  enrolled[, weight_kg := round((bmi * (true_height_cm / 100)^2 +
                        stats::rnorm(.N, sd = .18)), 1)]
  enrolled[, bmi := round(weight_kg / (height_cm / 100)^2, 1)]
  enrolled[, weight_status := data.table::fcase(
    bmi < 18.5, "Underweight",
    bmi < 25, "Normal weight",
    bmi < 30, "Overweight",
    default = "Obesity"
  )]
  public <- enrolled[, .(cpr, measurement_date = survey_date,
                          weight_kg, height_cm, bmi, weight_status)]
  data.table::setorder(public, cpr)
  if (!return_details) return(public)
  teacher <- eligible[, .(cpr, age_at_survey, sex,
    true_bmi_25 = bmi, adolescent_bmi, healthcare_need, adult_lifestyle_z,
    adult_random_change, nonselection_score, was_selected)]
  data.table::setorder(teacher, cpr)
  list(observed = public, selection_audit = teacher)
}

# --------------------- Hospital-recorded ADHD diagnoses ----------------------

# Illustrative age/sex-specific *first recorded diagnosis* rates (per year).
# The trend follows the general Danish pattern (higher rates in boys in
# childhood, later recognition in girls, increasing ascertainment over time).
# It is a teaching model, NOT a direct fit to Danish incidence microdata.
.adhd_rate_at_age <- function(age, sex) {
  knots <- c(0, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16, 18, 21, 25, 30, 36)
  male <- c(0, 0, .0002, .0010, .0030, .0060, .0085, .0095, .0085,
            .0075, .0065, .0060, .0050, .0040, .0028, .0020)
  female <- c(0, 0, .0001, .0003, .0010, .0020, .0034, .0044, .0060,
              .0073, .0080, .0085, .0080, .0070, .0040, .0030)
  ifelse(sex == "M",
         stats::approx(knots, male, xout = age, rule = 2)$y,
         stats::approx(knots, female, xout = age, rule = 2)$y)
}

# One row per first hospital/specialist-recorded diagnosis; NOT disease onset.
# ICD-10 F90.0, F90.1, F90.8 and F98.8 are used in Danish register studies.
# Medication-only ADHD cases are deliberately excluded from this definition.
# A latent characteristic shared with BMI and healthcare-related ascertainment
# introduces a modest noncausal childhood BMI/ADHD association for exercises.
simulate_adhd <- function(
    sample_size,
    administrative_censoring = as.Date("2025-12-31"),
    population,
    latent_traits,
    deaths,
    emigrations,
    first_registry_date = as.Date("2000-01-01"),
    diagnosis_multiplier = 1,
    seed = 109L) {

  .assert_inputs(sample_size, administrative_censoring, population)
  if (!inherits(first_registry_date, "Date") ||
      length(first_registry_date) != 1L || is.na(first_registry_date) ||
      first_registry_date > administrative_censoring) {
    stop("first_registry_date must be a Date not after the study cutoff")
  }
  if (!is.numeric(diagnosis_multiplier) ||
      length(diagnosis_multiplier) != 1L ||
      !is.finite(diagnosis_multiplier) || diagnosis_multiplier < 0) {
    stop("diagnosis_multiplier must be a nonnegative finite number")
  }
  set.seed(seed)
  p <- .with_vitals(population, deaths, emigrations,
                    administrative_censoring)
  traits <- data.table::as.data.table(latent_traits)
  required <- c("cpr", "bmi_stable_z", "socioeconomic_z", "healthcare_need")
  if (!all(required %in% names(traits)) || anyDuplicated(traits$cpr)) {
    stop("latent_traits is missing required unique identifiers/columns")
  }
  p <- merge(p, traits[, ..required], by = "cpr", all.x = TRUE,
             sort = FALSE)
  if (anyNA(p$bmi_stable_z) || anyNA(p$socioeconomic_z) ||
      anyNA(p$healthcare_need)) {
    stop("Every individual needs complete instructor-only latent traits")
  }

  # Stable individual diagnostic propensity, partially shared with traits
  # determining BMI. These variables are never exported to students.
  n <- nrow(p)
  p[, log_adhd_multiplier :=
      .24 * pmax(-3, pmin(3, bmi_stable_z)) +
      .10 * pmax(-3, pmin(3, socioeconomic_z)) +
      .14 * healthcare_need + stats::rnorm(n, sd = .42)]
  p[, adhd_date := as.Date(NA)]

  # Piecewise-exponential first-diagnosis hazard by integer age.
  # Within every age-year, stop observing at death, emigration or cutoff.
  # Delays are exponential so a shortened observation interval has a
  # proportionally smaller probability of diagnosis, not the full-year risk.
  for (age in 3:35) {
    start <- pmax(p$birth_date + as.integer(round(age * 365.2425)),
                  first_registry_date)
    finish <- pmin(p$birth_date + as.integer(round((age + 1) * 365.2425)),
                   p$last_possible_date)
    eligible <- which(is.na(p$adhd_date) & start < finish)
    if (!length(eligible)) next

    cal_year <- as.integer(format(start[eligible], "%Y"))
    calendar_factor <- pmin(1.4, pmax(.45, .45 + .036 * (cal_year - 2000)))
    # Downscale illustrative curves to represent hospital-diagnosis-only
    # ascertainment rather than hospital diagnoses plus medication records.
    annual_hazard <- diagnosis_multiplier * .75 *
      .adhd_rate_at_age(age, p$sex[eligible]) *
      calendar_factor * exp(p$log_adhd_multiplier[eligible])

    delay_days <- rep(Inf, length(eligible))
    positive <- which(annual_hazard > 0)
    if (length(positive)) {
      delay_days[positive] <- stats::rexp(length(positive),
                              rate = annual_hazard[positive] / 365.2425)
    }
    event <- which(delay_days < as.numeric(finish[eligible] - start[eligible]))
    if (length(event)) {
      p[eligible[event], adhd_date :=
          start[eligible[event]] + as.integer(floor(delay_days[event]))]
    }
  }

  out <- p[!is.na(adhd_date), .(cpr, adhd_date)]
  # A compact, recognizable ICD-10 diagnosis register. One first event/person.
  out[, icd10 := sample(c("F90.0", "F90.1", "F90.8", "F98.8"), .N,
                        replace = TRUE, prob = c(.83, .04, .08, .05))]
  data.table::setorder(out, cpr)
  out
}

# ----------------------------- Linkage checks ------------------------------

validate_simulated_data <- function(
    population, child_measurements, smoking, breastfeeding, adult_weight,
    emigrations, deaths,
    administrative_censoring = as.Date("2025-12-31"),
    measurement_audit = NULL,
    adult_selection_audit = NULL,
    adhd = NULL) {

  p <- data.table::as.data.table(population)
  m <- data.table::as.data.table(child_measurements)
  s <- data.table::as.data.table(smoking)
  b <- data.table::as.data.table(breastfeeding)
  a <- data.table::as.data.table(adult_weight)
  e <- data.table::as.data.table(emigrations)
  d <- data.table::as.data.table(deaths)

  stopifnot(!anyDuplicated(p$cpr), !anyDuplicated(s$cpr),
            !anyDuplicated(b$cpr), !anyDuplicated(a$cpr),
            !anyDuplicated(e$cpr), !anyDuplicated(d$cpr))
  for (dt in list(m, s, b, a, e, d)) {
    stopifnot(all(dt$cpr %in% p$cpr))
  }
  if (length(intersect(d$cpr, e$cpr))) {
    stop("A person has both death and emigration in the first-exit model. ",
         "Generate emigration_candidates, then deaths conditional on those ",
         "candidates, then use finalize_emigrations() to create emigrations.")
  }
  stopifnot(all(p$birth_date <= administrative_censoring),
            all(d$death_date <= administrative_censoring),
            all(e$emigration_date <= administrative_censoring))

  vital <- .with_vitals(p, d, e, administrative_censoring)
  check_dates <- function(dt, date_col, allow_birth_day = FALSE) {
    if (!nrow(dt)) return(invisible(TRUE))
    tmp <- merge(dt[, .(cpr, event_date = get(date_col))],
                 vital[, .(cpr, birth_date, last_possible_date)],
                 by = "cpr", all.x = TRUE, sort = FALSE)
    stopifnot(all(tmp$event_date <= administrative_censoring),
              all(tmp$event_date < tmp$last_possible_date))
    if (allow_birth_day) {
      stopifnot(all(tmp$event_date >= tmp$birth_date))
    } else {
      stopifnot(all(tmp$event_date > tmp$birth_date))
    }
    invisible(TRUE)
  }
  check_dates(m, "DATE")
  check_dates(s, "DATE")
  check_dates(b, "DATOSTOPPET", allow_birth_day = TRUE)
  check_dates(a, "measurement_date")
  if (!is.null(adhd)) {
    h <- data.table::as.data.table(adhd)
    stopifnot(all(c("cpr", "adhd_date", "icd10") %in% names(h)),
              !anyDuplicated(h$cpr), all(h$cpr %in% p$cpr),
              all(h$icd10 %in% c("F90.0", "F90.1", "F90.8", "F98.8")))
    check_dates(h, "adhd_date")
    stopifnot(all(h$adhd_date >= as.Date("2000-01-01")))
  }
  if (nrow(b)) {
    stopifnot(all(b$VARIGHED_DAGE >= 0), all(b$VARIGHED_DAGE <= 365),
              identical(as.integer(b$DATOSTOPPET - b$FOEDSELSDATO),
                        as.integer(b$VARIGHED_DAGE)))
  }
  if (nrow(s)) {
    stopifnot(all(s$PASSIVRYGNINGKODE %in% 0:2))
  }
  if (nrow(m)) {
    stopifnot(all(m$ALDER_AAR >= 0 & m$ALDER_AAR <= 17),
              all(m$ALDER_MAANED >= 0),
              all(is.na(m$BMIKATEGORIKODE[m$ALDER_AAR < 2])))
  }
  if (nrow(a)) {
    check <- merge(a[, .(cpr, measurement_date)],
                   p[, .(cpr, birth_date)], by = "cpr", sort = FALSE)
    ages <- as.numeric(check$measurement_date - check$birth_date) / 365.2425
    stopifnot(all(ages >= 24.5 & ages < 25.5),
              all(a$cpr %in% m$cpr),
              all(a$bmi > 10 & a$bmi < 80))
  }
  if (!is.null(measurement_audit)) {
    audit <- data.table::as.data.table(measurement_audit)
    stopifnot(nrow(audit) == nrow(m),
              identical(audit$cpr, m$cpr),
              identical(audit$DATE, m$DATE),
              identical(audit$student_row_number, seq_len(nrow(m))))
  }
  if (!is.null(adult_selection_audit)) {
    audit <- data.table::as.data.table(adult_selection_audit)
    stopifnot(sum(audit$was_selected) == nrow(a),
              all(a$cpr %in% audit$cpr))
  }

  registered <- data.table::uniqueN(m$cpr)
  eligible_n <- if (is.null(adult_selection_audit)) NA_integer_ else
    nrow(adult_selection_audit)
  summary <- data.table::data.table(
    measure = c("People", "Child measurement rows", "Children with measurements",
                "Median measurements per measured child", "Smoking rows",
                "Breastfeeding rows", "Age-25 eligible people",
                "Age-25 selected people", "Age-25 selection fraction",
                "Emigrations", "Deaths", "Duplicate childhood rows",
                "Missing childhood height", "Missing childhood weight"),
    value = c(nrow(p), nrow(m), registered,
      if (registered) stats::median(m[, .N, by = cpr]$N) else NA_real_,
      nrow(s), nrow(b), eligible_n, nrow(a),
      if (!is.na(eligible_n) && eligible_n > 0) nrow(a)/eligible_n else NA_real_,
      nrow(e), nrow(d),
      if (!is.null(measurement_audit)) sum(measurement_audit$is_duplicate)
        else sum(duplicated(m)),
      sum(is.na(m$HOEJDE_CM)), sum(is.na(m$VAEGT_GRAM)))
  )
  if (!is.null(adhd)) {
    summary <- data.table::rbindlist(list(
      summary,
      data.table::data.table(measure = "ADHD first diagnoses", value = nrow(adhd))
    ))
  }
  summary
}

# CSV and RDS exports. This helper is optional; the same is implemented as a
# file target in _targets.R. Instructor-only latent traits and audits should
# NEVER be written to the student folder.
write_simulated_dataset <- function(dataset, name,
                                    output_directory = "data/students") {
  dir.create(output_directory, showWarnings = FALSE, recursive = TRUE)
  file_csv <- file.path(output_directory, paste0(name, ".csv"))
  file_rds <- file.path(output_directory, paste0(name, ".rds"))
  data.table::fwrite(dataset, file_csv, na = "")
  saveRDS(dataset, file_rds)
  c(file_csv, file_rds)
}
