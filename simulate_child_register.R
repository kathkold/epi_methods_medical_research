# Synthetic Danish-style child health register for teaching.
# Uses data.table; synthetic IDs and municipality codes are NOT official.
# References: Andersen et al. (2023), doi:10.2147/CLEP.S423587;
# Cole & Lobstein (2012), doi:10.1111/j.2047-6310.2012.00064.x.
# Source this file from the project directory.

if (!requireNamespace("data.table", quietly = TRUE)) {
  stop("Install data.table first: install.packages('data.table')")
}
suppressPackageStartupMessages(library(data.table))

.start_of_register <- as.Date("2009-01-01")

.sex_curve <- function(age, sex, knots, female, male) {
  out <- rep(NA_real_, length(age))
  f <- which(sex == "F" & !is.na(age))
  m <- which(sex == "M" & !is.na(age))
  if (length(f)) out[f] <- approx(knots, female, xout = age[f], rule = 2)$y
  if (length(m)) out[m] <- approx(knots, male, xout = age[m], rule = 2)$y
  out
}

# Height and BMI means are invented teaching curves, NOT growth references.
.growth_knots <- c(0, .1, .25, .5, 1, 2, 3, 4, 6, 8, 10, 12, 14, 16, 17, 25, 31)
.height_f <- c(49.1, 54.5, 59.5, 65.8, 74.1, 86.6, 95, 102.5,
               115.5, 127, 138, 150.7, 160.3, 163, 163.5, 164.5, 164.5)
.height_m <- c(49.9, 55.3, 61.1, 67.6, 75.7, 87.8, 96.1, 103.4,
               116.4, 128, 138.5, 149.5, 163.1, 173, 175.1, 177.1, 177.1)
.bmi_f <- c(13.5, 15.3, 16.8, 17.4, 17.2, 16.5, 16, 15.7,
            15.6, 16, 16.9, 18.2, 19.6, 21, 21.5, 23.6, 23.7)
.bmi_m <- c(13.6, 15.4, 17, 17.7, 17.3, 16.6, 16.1, 15.9,
            15.8, 16.2, 17, 18.3, 19.8, 21.1, 21.6, 24, 24.1)

.height_at_age <- function(age, sex, height_z, puberty_shift) {
  ref <- .sex_curve(age, sex, .growth_knots, .height_f, .height_m)
  sd <- approx(c(0, 1, 6, 12, 17, 25, 31),
               c(1.9, 2.8, 4.4, 5.5, 6.5, 7, 7), xout = age, rule = 2)$y
  # Temporary pubertal timing differences fade by young adulthood.
  pmax(40, ref + sd * height_z +
         puberty_shift * exp(-.5 * ((age - 12.5) / 2.8)^2))
}

.bmi_at_age <- function(age, sex, bmi_z, early_bmi_z,
                        adolescent_bmi_z, growth_phase) {
  ref <- .sex_curve(age, sex, .growth_knots, .bmi_f, .bmi_m)
  sd <- approx(c(0, 1, 2, 6, 10, 14, 17, 25, 31),
               c(1, 1.2, 1.2, 1.7, 2, 2.8, 3.3, 4.1, 4.1),
               xout = age, rule = 2)$y
  z <- 0.80 * bmi_z + 0.32 * early_bmi_z * exp(-age / 4) +
    0.25 * adolescent_bmi_z * (1 - exp(-age / 8))
  pmax(10, ref + sd * z + 0.10 * sin(1.3 * age + growth_phase))
}

# First crossing of a piecewise-constant age-specific hazard; returns age.
# Independently sample times to death/emigration, then retain the FIRST event.
.event_age <- function(age_breaks, annual_rates, individual_multiplier) {
  n <- length(individual_multiplier)
  threshold <- -log(stats::runif(n))
  result <- rep(Inf, n)
  for (j in seq_len(length(age_breaks) - 1L)) {
    alive <- which(is.infinite(result))
    if (!length(alive)) break
    rate <- annual_rates[j] * individual_multiplier[alive]
    duration <- age_breaks[j + 1L] - age_breaks[j]
    crosses <- threshold[alive] <= rate * duration
    if (any(crosses)) {
      ii <- alive[crosses]
      result[ii] <- age_breaks[j] + threshold[ii] / rate[crosses]
    }
    if (any(!crosses)) {
      ii <- alive[!crosses]
      threshold[ii] <- threshold[ii] - rate[!crosses] * duration
    }
  }
  result
}

.read_iotf <- function(path) {
  if (!file.exists(path)) {
    stop("Missing IOTF reference CSV: ", path,
         ". Run from the project directory or set iotf_reference_file.")
  }
  dt <- fread(path)
  stopifnot(all(c("age_years", "sex", "underweight", "overweight", "obesity") %in% names(dt)),
            nrow(dt) == 66L,
            all(dt$sex %in% c("F", "M")),
            all(dt$underweight < dt$overweight),
            all(dt$overweight < dt$obesity))
  setorder(dt, sex, age_years)
  for (s in c("F", "M")) {
    stopifnot(isTRUE(all.equal(dt[sex == s, age_years], seq(2, 18, .5))))
  }
  dt
}

# IOTF reference: valid from the SECOND birthday until age 18 (exclusive here).
# Category codes 1:4 are teaching codes, not validated official DK codes.
.classify_iotf <- function(bmi, age, sex, ref) {
  result <- rep(NA_integer_, length(bmi))
  eligible <- is.finite(bmi) & is.finite(age) &
    age >= 2 & age < 18 & sex %in% c("F", "M")
  for (s in c("F", "M")) {
    idx <- which(eligible & sex == s)
    if (!length(idx)) next
    r <- ref[sex == s]
    under <- approx(r$age_years, r$underweight, xout = age[idx])$y
    over <- approx(r$age_years, r$overweight, xout = age[idx])$y
    obese <- approx(r$age_years, r$obesity, xout = age[idx])$y
    result[idx] <- 1L + as.integer(bmi[idx] >= under) +
      as.integer(bmi[idx] >= over) + as.integer(bmi[idx] >= obese)
  }
  labels <- c("Underweight", "Normal weight", "Overweight", "Obesity")
  list(code = result, label = labels[result])
}

# Main simulation. About 80% of adult-eligible, resident, surviving people are
# measured. The 80% is a deliberate exercise parameter, NOT a healthcare rate.
simulate_child_register <- function(
    n = 50000L,
    seed = 2026L,
    birth_years = 1995:2025,
    snapshot_cutoff = as.Date("2025-12-31"),
    register_start = .start_of_register,
    adult_measurement_prob = 0.80,
    mortality_multiplier = 1,
    emigration_multiplier = 1,
    height_weight_error_rate = 0.006,
    missing_item_rate = 0.004,
    duplicate_rate = 0.008,
    category_error_rate = 0.002,
    iotf_reference_file = "reference/iotf_cutoffs.csv",
    add_data_errors = TRUE) {

  stopifnot(length(n) == 1L, n >= 100L, n == as.integer(n),
            is.finite(seed), length(seed) == 1L,
            length(birth_years) >= 1L, all(birth_years >= 1900L),
            inherits(snapshot_cutoff, "Date"), inherits(register_start, "Date"),
            snapshot_cutoff >= register_start,
            all(birth_years <= as.integer(format(snapshot_cutoff, "%Y"))),
            length(adult_measurement_prob) == 1L,
            adult_measurement_prob > 0, adult_measurement_prob < 1,
            mortality_multiplier >= 0, emigration_multiplier >= 0,
            all(c(height_weight_error_rate, missing_item_rate,
                  duplicate_rate, category_error_rate) >= 0),
            all(c(height_weight_error_rate, missing_item_rate,
                  duplicate_rate, category_error_rate) < 1))
  set.seed(seed)
  n <- as.integer(n)
  ref <- .read_iotf(iotf_reference_file)

  # Synthetic population; older birth cohorts enable observed age-25 outcomes.
  years <- sample(birth_years, size = n, replace = TRUE)
  start <- as.Date(sprintf("%04d-01-01", years))
  end <- as.Date(sprintf("%04d-01-01", years + 1L))
  dob <- start + floor(runif(n) * as.numeric(end - start))
  muni_index <- sample.int(25L, n, replace = TRUE)
  regions <- c("Capital", "Zealand", "Southern Denmark", "Central Denmark", "North Denmark")
  educ <- sample(c("Low", "Medium", "High"), n, TRUE, prob = c(.22, .42, .36))

  people <- data.table(
    cpr = sprintf("SIM%08d", seq_len(n)),
    birth_date = dob,
    sex = sample(c("F", "M"), n, replace = TRUE),
    municipality = sprintf("M%03d", muni_index),
    municipality_name = sprintf("Synthetic municipality %02d", muni_index),
    region_code = sprintf("R%d", (muni_index - 1L) %/% 5L + 1L),
    region = regions[(muni_index - 1L) %/% 5L + 1L],
    parent_education = educ
  )

  people[, `:=`(
    height_z = rnorm(.N),
    early_bmi_z = rnorm(.N),
    adolescent_bmi_z = rnorm(.N),
    growth_phase = runif(.N, 0, 2 * pi),
    puberty_shift = rnorm(.N, 0, 1.2)
  )]
  people[, bmi_z := rnorm(.N) + fcase(
    parent_education == "Low", .25,
    parent_education == "Medium", .08,
    default = -.10
  )]

  # Age-specific annual cause-specific rates (TEACHING APPROXIMATIONS only).
  # Infant mortality is much higher than during school years; mortality rises
  # again during adolescence. Do not multiply rates to create more events.
  breaks <- c(0, 1, 5, 10, 15, 20, 25, 30, 35)
  death_m <- c(.0029, .00015, .000075, .000050, .00017, .00032, .00038, .00048)
  death_f <- c(.0024, .00012, .000040, .000040, .00009, .00013, .00016, .00024)
  move_rates <- c(.004, .006, .006, .007, .010, .014, .012, .010)
  # One piecewise draw per sex group, with age-dependent sex-specific hazard.
  t_death <- rep(Inf, n)
  for (s in c("M", "F")) {
    id <- which(people$sex == s)
    rate <- if (s == "M") death_m else death_f
    # Rate vectors already account for sex; only education multiplier here.
    mod <- ifelse(people$parent_education[id] == "Low", 1.15, 1) *
      mortality_multiplier
    t_death[id] <- .event_age(breaks, rate, mod)
  }
  t_emig <- .event_age(breaks, move_rates,
                        emigration_multiplier *
                          ifelse(people$parent_education == "High", 1.15, .95))

  # First observed event only (emigration terminates domestic observation).
  death_first <- is.finite(t_death) & t_death < t_emig
  emig_first <- is.finite(t_emig) & t_emig < t_death
  people[, `:=`(death_date = as.Date(NA), emigration_date = as.Date(NA))]
  if (any(death_first)) {
    people[which(death_first), death_date :=
             birth_date + as.integer(round(t_death[death_first] * 365.25))]
  }
  if (any(emig_first)) {
    people[which(emig_first), emigration_date :=
             birth_date + as.integer(round(t_emig[emig_first] * 365.25))]
  }
  people[!is.na(death_date) & death_date > snapshot_cutoff, death_date := as.Date(NA)]
  people[!is.na(emigration_date) & emigration_date > snapshot_cutoff,
         emigration_date := as.Date(NA)]
  # A simulated event can occur on date of birth (infant death/emigration).
  # Such children will simply have no subsequently recorded examinations.

  # Visit opportunities (not guaranteed captured): more in infancy, with
  # school measurements around entry, middle school, and adolescence.
  schedule <- data.table(
    visit_id = seq_len(13L),
    target_age = c(.10, .25, .5, .8, 1, 2, 3, 4, 5,
                   5.8, 9.5, 14.5, 16.3),
    jitter = c(.04, .06, .08, .12, .13, .20, .25, .30, .35,
               .45, 1.0, 1.0, .55),
    base_capture = c(.82, .79, .77, .72, .62, .43, .35, .32, .30,
                     .87, .67, .83, .35),
    source = c(rep("health_nurse", 4), rep("gp_or_nurse", 5),
               rep("school_nurse", 4))
  )
  candidates <- CJ(cpr = people$cpr, visit_id = schedule$visit_id)
  candidates <- merge(candidates, people, by = "cpr", sort = FALSE)
  candidates <- merge(candidates, schedule, by = "visit_id", sort = FALSE)
  candidates[, age_at_visit := pmax(.01, target_age +
                                      runif(.N, min = -1, max = 1) * jitter)]
  candidates[, DATE := birth_date + as.integer(round(age_at_visit * 365.25))]
  candidates <- candidates[
    DATE >= register_start & DATE <= snapshot_cutoff &
      age_at_visit < 18 &
      (is.na(death_date) | DATE < death_date) &
      (is.na(emigration_date) | DATE < emigration_date)
  ]

  # Municipality differences model technical/non-random recording variation,
  # not measured socioeconomic differences between Danish municipalities.
  muni_factors <- runif(25L, .85, 1.07)
  muni_factors[3L] <- .62
  people[, municipality_factor := muni_factors[muni_index]]
  people[, ever_recordable := runif(.N) < .96]
  candidates[people, on = "cpr", `:=`(
    municipality_factor = i.municipality_factor,
    ever_recordable = i.ever_recordable
  )]
  candidates[, measurement_year := as.integer(format(DATE, "%Y"))]
  candidates[, calendar_factor := fcase(
    measurement_year < 2012L, .55,
    measurement_year <= 2017L, 1.00,
    default = .83
  )]
  candidates[, capture_prob := pmin(.99, base_capture *
                                     municipality_factor * calendar_factor *
                                     fifelse(parent_education == "Low", .92, 1))]
  candidates <- candidates[ever_recordable & runif(.N) < capture_prob]

  # Latent growth -> clean measured heights (0.5 cm) and weights (10 grams).
  candidates[, true_height_cm := .height_at_age(
    age_at_visit, sex, height_z, puberty_shift)]
  candidates[, true_bmi := .bmi_at_age(
    age_at_visit, sex, bmi_z, early_bmi_z, adolescent_bmi_z, growth_phase)]
  candidates[, true_weight_kg := true_bmi * (true_height_cm / 100)^2]
  candidates[, clean_height_cm := round((true_height_cm +
                                           rnorm(.N, sd = .20)) * 2) / 2]
  candidates[, clean_weight_grams := as.integer(round(
    (true_weight_kg + rnorm(.N, sd = .07)) * 1000 / 10) * 10)]
  candidates[, clean_bmi := (clean_weight_grams / 1000) /
               (clean_height_cm / 100)^2]
  ic <- .classify_iotf(candidates$clean_bmi, candidates$age_at_visit,
                       candidates$sex, ref)
  candidates[, `:=`(BMIKATEGORIKODE = ic$code,
                    BMIKATEGORINAVN = ic$label)]

  # The historical data dictionary includes DOB, sex/municipality/region
  # codes and labels. Omit school-related fields by explicit course choice.
  candidates[, `:=`(
    FOEDSELSDATO = birth_date,
    KOENSKODE = fifelse(sex == "M", 1L, 2L),
    KOENSNAVN = fifelse(sex == "M", "Boy", "Girl"),
    KOMMUNEKODE = municipality,
    KOMMUNENAVN = municipality_name,
    REGIONSKODE = region_code,
    REGIONSNAVN = region,
    HOEJDE_CM = clean_height_cm,
    VAEGT_GRAM = clean_weight_grams
  )]
  candidates[, ALDER_AAR := floor(as.numeric(DATE - FOEDSELSDATO) / 365.25)]
  candidates[, ALDER_MAANED := pmax(0L, as.integer(
    (as.integer(format(DATE, "%Y")) - as.integer(format(FOEDSELSDATO, "%Y"))) * 12L +
      (as.integer(format(DATE, "%m")) - as.integer(format(FOEDSELSDATO, "%m"))) -
      (as.integer(format(DATE, "%d")) < as.integer(format(FOEDSELSDATO, "%d")))
  ))]
  candidates[, OPRETTELSESDATO := pmin(
    DATE + as.integer(pmin(120, rexp(.N, rate = 1 / 14))), snapshot_cutoff)]

  measurement_cols <- c(
    "cpr", "DATE", "OPRETTELSESDATO", "FOEDSELSDATO",
    "ALDER_AAR", "ALDER_MAANED", "KOENSKODE", "KOENSNAVN",
    "KOMMUNEKODE", "KOMMUNENAVN", "REGIONSKODE", "REGIONSNAVN",
    "HOEJDE_CM", "VAEGT_GRAM", "BMIKATEGORIKODE", "BMIKATEGORINAVN",
    "source"
  )
  setorder(candidates, cpr, DATE, visit_id)
  candidates[, source_measurement_id := seq_len(.N)]
  teacher_clean_measurements <- candidates[, c("source_measurement_id", measurement_cols), with = FALSE]
  records <- candidates[, c("source_measurement_id", measurement_cols,
                            "true_height_cm", "true_weight_kg", "true_bmi"),
                        with = FALSE]
  records[, `:=`(height_error = "none", weight_error = "none",
                 category_error = FALSE, missing_height = FALSE,
                 missing_weight = FALSE, is_duplicate = FALSE)]

  if (isTRUE(add_data_errors) && nrow(records) > 0L) {
    nr <- nrow(records)
    bad_n <- min(nr, as.integer(round(nr * height_weight_error_rate)))
    if (bad_n > 0L) {
      idx <- sample.int(nr, bad_n)
      kinds <- sample(c("height_x10", "height_div10", "weight_x10",
                        "weight_div10", "copied_height_to_weight",
                        "height_minus_12cm"), bad_n, TRUE)
      for (kind in unique(kinds)) {
        ii <- idx[kinds == kind]
        if (kind == "height_x10") {
          records[ii, `:=`(HOEJDE_CM = HOEJDE_CM * 10,
                          height_error = kind)]
        } else if (kind == "height_div10") {
          records[ii, `:=`(HOEJDE_CM = HOEJDE_CM / 10,
                          height_error = kind)]
        } else if (kind == "weight_x10") {
          records[ii, `:=`(VAEGT_GRAM = as.integer(VAEGT_GRAM * 10),
                          weight_error = kind)]
        } else if (kind == "weight_div10") {
          records[ii, `:=`(VAEGT_GRAM = as.integer(round(VAEGT_GRAM / 10)),
                          weight_error = kind)]
        } else if (kind == "copied_height_to_weight") {
          # Numerically equal although the two columns use different units.
          records[ii, `:=`(VAEGT_GRAM = as.integer(round(HOEJDE_CM)),
                          weight_error = kind)]
        } else if (kind == "height_minus_12cm") {
          records[ii, `:=`(HOEJDE_CM = HOEJDE_CM - 12,
                          height_error = kind)]
        }
      }
    }
    mh <- min(nr, as.integer(round(nr * missing_item_rate)))
    mw <- min(nr, as.integer(round(nr * missing_item_rate)))
    if (mh) records[sample.int(nr, mh), `:=`(
      HOEJDE_CM = NA_real_, missing_height = TRUE)]
    if (mw) records[sample.int(nr, mw), `:=`(
      VAEGT_GRAM = NA_integer_, missing_weight = TRUE)]
    # Category errors may create disagreement with recalculated BMI.
    nk <- min(nr, as.integer(round(nr * category_error_rate)))
    eligible_code <- which(!is.na(records$BMIKATEGORIKODE))
    nk <- min(nk, length(eligible_code))
    if (nk > 0L) {
      k <- sample(eligible_code, nk)
      newcode <- (records$BMIKATEGORIKODE[k] %% 4L) + 1L
      records[k, `:=`(BMIKATEGORIKODE = newcode,
                      BMIKATEGORINAVN = c("Underweight", "Normal weight",
                                           "Overweight", "Obesity")[newcode],
                      category_error = TRUE)]
    }
    nd <- min(nr, as.integer(round(nr * duplicate_rate)))
    if (nd > 0L) {
      duplicates <- copy(records[sample.int(nr, nd)])
      duplicates[, is_duplicate := TRUE]
      records <- rbindlist(list(records, duplicates), use.names = TRUE)
    }
  }

  setorder(records, cpr, DATE, source_measurement_id, is_duplicate)
  child_measurements <- records[, ..measurement_cols]
  teacher_record_audit <- records[, .(
    row_in_student_file = seq_len(.N), cpr, DATE, source_measurement_id,
    is_duplicate, height_error, weight_error, category_error,
    missing_height, missing_weight,
    true_height_cm, true_weight_kg, true_bmi
  )]

  # Measurements at approximately age 25: historically observable cohorts ONLY.
  # Selection deliberately depends on underlying adiposity and characteristics.
  people[, adult_date := birth_date +
           as.integer(round(25 * 365.25)) + sample(-40:80, .N, TRUE)]
  people[, eligible_for_adult :=
           adult_date >= register_start & adult_date <= snapshot_cutoff &
           (is.na(death_date) | adult_date < death_date) &
           (is.na(emigration_date) | adult_date < emigration_date)]
  people[, adult_true_height_cm := .height_at_age(
    rep(25, .N), sex, height_z, puberty_shift)]
  people[, adult_true_bmi := pmax(15, .bmi_at_age(
    rep(25, .N), sex, bmi_z, early_bmi_z, adolescent_bmi_z,
    growth_phase) + rnorm(.N, sd = 2.0))]
  people[, adult_height_cm := round((adult_true_height_cm +
                                       rnorm(.N, sd = .25)) * 2) / 2]
  people[, adult_weight_kg := round(
    adult_true_bmi * (adult_true_height_cm / 100)^2 + rnorm(.N, sd = .2), 1)]

  people[, adult_measurement_prob := NA_real_]
  eligible_idx <- which(people$eligible_for_adult)
  if (length(eligible_idx) > 0L) {
    lp <- with(people[eligible_idx],
               .38 * bmi_z + .23 * (sex == "F") +
                 .18 * (parent_education == "Low") -
                 .14 * (parent_education == "High"))
    # Calibrate mean probability to requested level among eligible residents.
    intercept <- uniroot(function(b) mean(plogis(b + lp)) -
                           adult_measurement_prob, c(-20, 20))$root
    people[eligible_idx, adult_measurement_prob := plogis(intercept + lp)]
  }
  people[, adult_observed := FALSE]
  if (length(eligible_idx) > 0L) {
    people[eligible_idx, adult_observed :=
             runif(.N) < adult_measurement_prob]
  }
  adult_weight <- people[adult_observed == TRUE, .(
    cpr, measurement_date = adult_date,
    height_cm = adult_height_cm, weight_kg = adult_weight_kg
  )]
  adult_weight[, bmi := round(weight_kg / (height_cm / 100)^2, 1)]
  adult_weight[, weight_status := fcase(
    bmi < 18.5, "Underweight",
    bmi < 25, "Normal weight",
    bmi < 30, "Overweight",
    default = "Obesity"
  )]

  # Public tables: student does not see underlying values or error flags.
  population <- people[, .(cpr, birth_date, sex, municipality, region)]
  parental_education <- people[, .(cpr, parent_education)]
  emigrations <- people[!is.na(emigration_date), .(cpr, emigration_date)]
  deaths <- people[!is.na(death_date), .(cpr, death_date)]

  teacher_truth <- people[, .(
    cpr, height_z, bmi_z, early_bmi_z, adolescent_bmi_z,
    parent_education, ever_recordable, municipality_factor,
    emigration_date, death_date, adult_date, eligible_for_adult,
    adult_measurement_prob, adult_observed,
    latent_bmi_at_25 = fifelse(eligible_for_adult, adult_true_bmi, NA_real_)
  )]
  for (dt in list(population, parental_education, adult_weight,
                  emigrations, deaths, teacher_truth)) setkey(dt, cpr)
  setkey(child_measurements, cpr)
  # Re-align instructor's audit to public table order after keying.
  setkey(teacher_record_audit, cpr)
  teacher_record_audit[, row_in_student_file := seq_len(.N)]
  setkey(teacher_clean_measurements, cpr)

  list(
    population = population,
    child_measurements = child_measurements,
    parental_education = parental_education,
    adult_weight = adult_weight,
    emigrations = emigrations,
    deaths = deaths,
    teacher_truth = teacher_truth,
    teacher_clean_measurements = teacher_clean_measurements,
    teacher_record_audit = teacher_record_audit,
    settings = list(n = n, seed = seed, snapshot_cutoff = snapshot_cutoff,
                    register_start = register_start,
                    birth_years = birth_years,
                    adult_measurement_prob = adult_measurement_prob,
                    mortality_multiplier = mortality_multiplier,
                    emigration_multiplier = emigration_multiplier,
                    iotf_reference_file = iotf_reference_file)
  )
}

validate_child_register <- function(sim, verbose = TRUE) {
  p <- sim$population
  g <- sim$child_measurements
  a <- sim$adult_weight
  d <- sim$deaths
  e <- sim$emigrations
  cutoff <- sim$settings$snapshot_cutoff
  start <- sim$settings$register_start
  stopifnot(!anyDuplicated(p$cpr), !anyDuplicated(a$cpr),
            !anyDuplicated(d$cpr), !anyDuplicated(e$cpr),
            all(g$cpr %in% p$cpr), all(a$cpr %in% p$cpr),
            all(d$cpr %in% p$cpr), all(e$cpr %in% p$cpr),
            !length(intersect(e$cpr, d$cpr)),
            all(g$DATE >= start & g$DATE <= cutoff),
            all(g$DATE >= g$FOEDSELSDATO),
            all(g$ALDER_AAR >= 0 & g$ALDER_AAR <= 17),
            all(g$HOEJDE_CM[!is.na(g$HOEJDE_CM)] > 0),
            all(g$VAEGT_GRAM[!is.na(g$VAEGT_GRAM)] >= 0),
            all(is.na(g$BMIKATEGORIKODE[g$ALDER_AAR < 2])),
            all(a$measurement_date >= start & a$measurement_date <= cutoff),
            all(d$death_date <= cutoff), all(e$emigration_date <= cutoff))
  if (nrow(g)) {
    last <- merge(g[, .(cpr, DATE)], d, by = "cpr")
    stopifnot(all(last$DATE < last$death_date))
    last <- merge(g[, .(cpr, DATE)], e, by = "cpr")
    stopifnot(all(last$DATE < last$emigration_date))
  }
  if (nrow(a)) {
    adult_info <- merge(a, p[, .(cpr, birth_date)], by = "cpr")
    adult_age <- as.numeric(adult_info$measurement_date - adult_info$birth_date) / 365.25
    stopifnot(all(adult_age > 24.8 & adult_age < 25.4))
    stopifnot(all(merge(a[, .(cpr, measurement_date)], d, by = "cpr")$measurement_date <
                    merge(a[, .(cpr, measurement_date)], d, by = "cpr")$death_date))
    stopifnot(all(merge(a[, .(cpr, measurement_date)], e, by = "cpr")$measurement_date <
                    merge(a[, .(cpr, measurement_date)], e, by = "cpr")$emigration_date))
  }
  audit <- sim$teacher_record_audit
  stopifnot(nrow(audit) == nrow(g),
            identical(audit$cpr, g$cpr),
            identical(audit$DATE, g$DATE),
            identical(audit$row_in_student_file, seq_len(nrow(g))))
  eligible <- sim$teacher_truth[eligible_for_adult == TRUE]
  summary <- data.table(
    metric = c("Population", "Child measurements", "Children with measurements",
               "Adult-eligible survivors/residents", "Adult measured",
               "Adult measurement fraction among eligible",
               "Deaths", "Emigrations", "Child duplicate rows",
               "Child missing height", "Child missing weight"),
    value = c(nrow(p), nrow(g), uniqueN(g$cpr), nrow(eligible), nrow(a),
              if (nrow(eligible)) nrow(a) / nrow(eligible) else NA_real_,
              nrow(d), nrow(e), sum(audit$is_duplicate),
              sum(is.na(g$HOEJDE_CM)), sum(is.na(g$VAEGT_GRAM)))
  )
  if (verbose) print(summary)
  invisible(summary)
}

write_child_register <- function(sim, directory = "data/synthetic",
                                 include_instructor = TRUE,
                                 instructor_directory = file.path(dirname(directory),
                                                                  "instructor")) {
  dir.create(directory, recursive = TRUE, showWarnings = FALSE)
  student_names <- c("population", "child_measurements", "parental_education",
                     "adult_weight", "emigrations", "deaths")
  for (name in student_names) {
    fwrite(sim[[name]], file.path(directory, paste0(name, ".csv")), na = "")
    saveRDS(sim[[name]], file.path(directory, paste0(name, ".rds")))
  }
  if (isTRUE(include_instructor)) {
    dir.create(instructor_directory, recursive = TRUE, showWarnings = FALSE)
    for (name in c("teacher_truth", "teacher_clean_measurements",
                   "teacher_record_audit")) {
      saveRDS(sim[[name]], file.path(instructor_directory, paste0(name, ".rds")))
    }
    summary <- validate_child_register(sim, verbose = FALSE)
    fwrite(summary, file.path(instructor_directory, "validation_summary.csv"))
  }
  invisible(file.path(directory, paste0(student_names, ".rds")))
}
