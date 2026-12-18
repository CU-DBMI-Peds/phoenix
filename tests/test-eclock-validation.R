library(phoenix)
source("utilities.R")

# The eclock argument names a column; its values must be numeric. In particular,
# sorting numeric-looking strings such as "1", "10", "2" is not chronological.
expect_clock_error <- function(expr) {
  err <- tryCatch(expr, error = identity)
  stopifnot(inherits(err, "error"))
  stopifnot(
    grepl("encounter_clock", conditionMessage(err), fixed = TRUE),
    grepl("numeric vector", conditionMessage(err), fixed = TRUE)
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
  list = list(10, 2, 1)
)
methods <- c("cod", "olm", "ccd", "fcd", "timepoint")

for (backend in c("DF", "DT", "TB")) {
  prepare_input <- function(x, fun = prepare_spo2) {
    fun(make_backends(x)[[backend]], id.vars = "encounter_id",
        eclock = "encounter_clock", value.var = "value", verbose = FALSE)
  }

  for (clock in invalid_clocks) {
    # Both continuous and discrete inputs use the shared validation helper.
    bad_raw <- raw
    bad_raw[["encounter_clock"]] <- clock
    expect_clock_error(prepare_input(bad_raw))
    bad_raw[["value"]] <- c(1, 0, 1)
    expect_clock_error(prepare_input(bad_raw, prepare_o2support))

    # Retaining a prepared class must not bypass validation after a caller
    # changes a column. Check both single and mixed-input assembly.
    bad_input <- prepare_input(raw)
    bad_input[["encounter_clock"]] <- clock
    expect_clock_error(prepare_phoenix_data(spo2 = bad_input, verbose = FALSE))
    support <- prepare_input(transform(raw, value = 1), prepare_o2support)
    expect_clock_error(prepare_phoenix_data(
      spo2 = bad_input, o2support = support, verbose = FALSE
    ))
    support[["encounter_clock"]] <- clock
    expect_clock_error(prepare_phoenix_data(
      spo2 = prepare_input(raw), o2support = support, verbose = FALSE
    ))

    prepared <- prepare_phoenix_data(spo2 = prepare_input(raw), verbose = FALSE)
    prepared[["encounter_clock"]] <- clock
    for (method in methods) {
      expect_clock_error(score_prepared_phoenix_data(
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
      spo2 = prepare_input(valid_raw), verbose = FALSE
    )
    stopifnot(
      identical(prepared[["encounter_clock"]], sort(clock)),
      identical(prepared[["SPO2"]], c(94, 92, 90))
    )
    scored <- score_prepared_phoenix_data(
      prepared, T0 = 0, T1 = 3, aggregation = "timepoint", verbose = FALSE
    )
    stopifnot(identical(
      scored[["encounter_clock"]], sort(clock[clock >= 0 & clock < 3])
    ))
  }
}
