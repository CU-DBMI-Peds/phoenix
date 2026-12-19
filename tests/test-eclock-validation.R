library(phoenix)
source("utilities.R")

# The eclock argument names a column; its values must be numeric. In particular,
# sorting numeric-looking strings such as "1", "10", "2" is not chronological.
expect_clock_error <- function(expr, expected = "numeric vector") {
  err <- tryCatch(expr, error = identity)
  stopifnot(inherits(err, "error"))
  stopifnot(
    grepl("encounter_clock", conditionMessage(err), fixed = TRUE),
    grepl(expected, conditionMessage(err), fixed = TRUE)
  )
}

raw <- data.frame(
  encounter_id = rep("E1", 3),
  encounter_clock = c(10, 2, 1),
  value = c(90, 92, 94)
)
invalid_clocks <- list(
  character = c("10", "2", "1"),
  factor = factor(c("10", "2", "1")),
  logical = c(TRUE, FALSE, TRUE),
  complex = c(10, 2, 1) + 1i,
  list = list(10, 2, 1),
  missing_double = c(10, NA_real_, 1),
  missing_integer = c(10L, NA_integer_, 1L),
  nan = c(10, NaN, 1),
  positive_infinity = c(10, Inf, 1),
  negative_infinity = c(10, -Inf, 1),
  all_invalid = c(NA_real_, NaN, Inf),
  duplicate_missing = c(NA_real_, NA_real_, 1)
)
methods <- c("cod", "olm", "ccd", "fcd", "timepoint")

for (backend in c("DF", "DT", "TB")) {
  prepare_input <- function(x, fun = prepare_spo2) {
    fun(make_backends(x)[[backend]], id.vars = "encounter_id",
        eclock = "encounter_clock", value.var = "value", verbose = FALSE)
  }

  for (clock in invalid_clocks) {
    expected <- "numeric vector"
    if (is.numeric(clock)) {
      n <- sum(!is.finite(clock))
      expected <- sprintf(
        paste0("Encounter-clock column 'encounter_clock' contains %d missing or infinite value%s. ",
               "Supply finite numeric times or explicitly remove the affected observations before preparation or scoring."),
        n, if (n == 1L) "" else "s"
      )
    }
    check_clock <- function(expr) expect_clock_error(expr, expected)
    # Both continuous and discrete inputs use the shared validation helper.
    bad_raw <- raw
    bad_raw[["encounter_clock"]] <- clock
    check_clock(prepare_input(bad_raw))
    bad_raw[["value"]] <- c(1, 0, 1)
    check_clock(prepare_input(bad_raw, prepare_o2support))

    # Retaining a prepared class must not bypass validation after a caller
    # changes a column. Check both single and mixed-input assembly.
    bad_input <- prepare_input(raw)
    bad_input[["encounter_clock"]] <- clock
    check_clock(prepare_phoenix_data(spo2 = bad_input, verbose = FALSE))
    support <- prepare_input(transform(raw, value = 1), prepare_o2support)
    check_clock(prepare_phoenix_data(
      spo2 = bad_input, o2support = support, verbose = FALSE
    ))
    support[["encounter_clock"]] <- clock
    check_clock(prepare_phoenix_data(
      spo2 = prepare_input(raw), o2support = support, verbose = FALSE
    ))

    prepared <- prepare_phoenix_data(spo2 = prepare_input(raw),
                                     T0 = 1, verbose = FALSE)
    prepared[["encounter_clock"]] <- clock
    for (method in methods) {
      check_clock(score_prepared_phoenix_data(
        prepared, T0 = 0, T1 = 3, aggregation = method, verbose = FALSE
      ))
    }
  }

  # Integer and double clocks remain accepted, including fractional and
  # negative minutes. Assembly sorts numerically and scoring filters numerically.
  for (clock in list(c(10L, 2L, 1L), c(10, 2, 1), c(10.5, 2.5, -1.5))) {
    valid_raw <- raw
    valid_raw[["encounter_clock"]] <- clock
    prepared <- prepare_phoenix_data(
      spo2 = prepare_input(valid_raw), T0 = min(clock), verbose = FALSE
    )
    stopifnot(
      identical(prepared[["encounter_clock"]], sort(clock)),
      identical(prepared[["SPO2"]], c(94, 92, 90))
    )
    scored <- score_prepared_phoenix_data(
      prepared, T0 = min(clock), T1 = 11, aggregation = "timepoint", verbose = FALSE
    )
    stopifnot(identical(
      scored[["encounter_clock"]], sort(clock)
    ))
  }

  # Empty numeric clocks are valid for individual input preparation. Age is
  # static, so a missing raw clock on an age record is not an observation time.
  stopifnot(nrow(prepare_input(raw[0, ])) == 0L)
  age_raw <- data.frame(encounter_id = "E1", encounter_clock = NA_real_, value = 24)
  age <- prepare_age(make_backends(age_raw)[[backend]], id.vars = "encounter_id",
                     value.var = "value", verbose = FALSE)
  stopifnot(nrow(age) == 1L, identical(age[["AGE"]], 24))
}
