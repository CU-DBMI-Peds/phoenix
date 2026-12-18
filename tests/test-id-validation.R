library(phoenix)
source("utilities.R")

expect_id_error <- function(expr, rows, columns) {
  err <- tryCatch(expr, error = identity)
  stopifnot(inherits(err, "error"))
  stopifnot(identical(conditionMessage(err), sprintf(
    paste0("Missing encounter identifiers in %d row%s. Affected columns: %s. ",
           "Complete these identifiers or explicitly remove the affected rows before preparation or scoring."),
    rows, if (rows == 1L) "" else "s", paste(columns, collapse = ", ")
  )))
}

raw <- data.frame(
  site = rep("H1", 3),
  encounter = rep("E1", 3),
  clock = c(0, 0, 1),
  value = c(90, 92, 94)
)
bad_ids <- list(
  missing_character = c(NA_character_, NA_character_, "E1"),
  blank = c("", "", "E1"),
  whitespace = c(" \t", "\r\n", "E1"),
  factor_missing = factor(c(NA_character_, NA_character_, "E1")),
  factor_blank = factor(c("", " ", "E1")),
  missing_integer = c(NA_integer_, NA_integer_, 0L),
  missing_numeric = c(NA_real_, NaN, 0)
)

for (backend in c("DF", "DT", "TB")) {
  prep <- function(x, ids = c("site", "encounter"), fun = prepare_spo2) {
    args <- list(x = make_backends(x)[[backend]], id.vars = ids,
                 value.var = "value", verbose = FALSE)
    if (!identical(fun, prepare_age)) args$eclock <- "clock"
    do.call(fun, args)
  }

  # All missing-ID rows must error, whether their observation times match or
  # differ. Exercise each component of a composite ID and a single-column ID.
  for (ids in list("encounter", c("site", "encounter"))) {
    for (id in ids) {
      for (values in bad_ids) {
        for (times in list(c(0, 0, 1), c(0, 1, 2))) {
          bad <- raw
          bad[[id]] <- values
          bad$clock <- times
          expect_id_error(prep(bad, ids), 2L, id)
        }
      }
    }
  }

  # Count rows, not missing cells, and report all affected columns in ID order.
  bad <- raw
  bad$site <- c(NA, "", "H1")
  bad$encounter <- c("", "E1", NA)
  expect_id_error(prep(bad), 3L, c("site", "encounter"))
  bad <- raw
  bad$encounter[1] <- NA
  expect_id_error(prep(bad), 1L, "encounter")
  expect_id_error(prep(transform(bad, value = 1), fun = prepare_o2support),
                  1L, "encounter")
  expect_id_error(prep(transform(bad, value = 24), fun = prepare_age),
                  1L, "encounter")

  # Modified prepared objects must be rejected before joining or aggregation.
  # Cover missing and blank values, and corruption in either assembly input.
  for (missing_id in list(NA_character_, " \t")) {
    observation <- prep(raw)
    observation$encounter[1] <- missing_id
    expect_id_error(prepare_phoenix_data(spo2 = observation, verbose = FALSE),
                    1L, "encounter")
    support <- prep(transform(raw, value = 1), fun = prepare_o2support)
    expect_id_error(prepare_phoenix_data(
      spo2 = observation, o2support = support, verbose = FALSE
    ), 1L, "encounter")
    support$site[1] <- missing_id
    expect_id_error(prepare_phoenix_data(
      spo2 = prep(raw), o2support = support, verbose = FALSE
    ), 1L, "site")

    age <- prep(transform(raw, value = 24), fun = prepare_age)
    age$encounter[1] <- missing_id
    expect_id_error(prepare_phoenix_data(
      spo2 = prep(raw), age = age, verbose = FALSE
    ), 1L, "encounter")

    prepared <- prepare_phoenix_data(spo2 = prep(raw), verbose = FALSE)
    prepared$encounter[1] <- missing_id
    for (method in c("cod", "olm", "ccd", "fcd", "timepoint")) {
      # The invalid row is outside this window: validation must precede filtering.
      expect_id_error(score_prepared_phoenix_data(
        prepared, T0 = 10, T1 = 20, aggregation = method, verbose = FALSE
      ), 1L, "encounter")
    }
  }

  # Valid numeric zero, character, and factor IDs must survive the full workflow.
  for (ids in list(c(0L, 0L, 1L), c(0, 0, 1), c("0", "0", "E1"),
                   factor(c("0", "0", "E1")))) {
    good <- raw
    good$encounter <- ids
    input <- prep(good)
    stopifnot(nrow(input) == 2L,
              identical(sort(unique(input$encounter)), sort(unique(ids))))
    prepared <- prepare_phoenix_data(spo2 = input, verbose = FALSE)
    scored <- score_prepared_phoenix_data(prepared, verbose = FALSE)
    stopifnot(nrow(scored) == 2L,
              identical(sort(unique(scored$encounter)), sort(unique(ids))))
  }

  # Zero-row preparation is still supported; an empty ID vector has no bad rows.
  stopifnot(nrow(prep(raw[0, ])) == 0L)
}
