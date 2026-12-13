# Run from the project root after source("simulation/run.R").
# Check both emigration export formats and their linkage to the population.
stopifnot(file.exists("data/emigrations.rds"),
          file.exists("data/emigrations.csv"))
e <- readRDS("data/emigrations.rds")
p <- readRDS("data/population.rds")
stopifnot(data.table::is.data.table(e),
          identical(names(e), c("cpr", "emigration_date")),
          inherits(e$emigration_date, "Date"),
          !anyNA(e$cpr), !anyNA(e$emigration_date),
          !anyDuplicated(e$cpr),
          all(e$cpr %in% p$cpr),
          all(e$emigration_date <= as.Date("2025-12-31")))
csv <- data.table::fread("data/emigrations.csv", colClasses = "character")
stopifnot(identical(names(csv), names(e)),
          identical(csv$cpr, e$cpr),
          identical(as.Date(csv$emigration_date), e$emigration_date))
message("Emigration dataset checks passed: ", nrow(e), " records")
