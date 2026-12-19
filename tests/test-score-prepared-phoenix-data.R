library(phoenix)
source("utilities.R")

################################################################################
# file: tests/test-score-prepared-phoenix-data.R
#
# End-to-end tests for the operationalization workflow:
#   prepare_<input>() -> prepare_phoenix_data() -> score_prepared_phoenix_data()
#
# The fixture has two encounters.  E1 has suspected infection and organ
# dysfunction across all Phoenix/Phoenix-8 systems.  E2 has organ dysfunction
# without suspected infection, so ODS is positive and PSS is zero.
################################################################################

id.vars <- c("hospital", "patient", "encounter")
eclock <- "minutes_from_admission"

make_observations <- function(value.var, values) {
  x <-
    data.frame(
      hospital = c("H1", "H1"),
      patient = c("P1", "P2"),
      encounter = c("E1", "E2"),
      minutes_from_admission = c(0, 0),
      value = values,
      stringsAsFactors = FALSE
    )
  names(x)[names(x) == "value"] <- value.var
  x
}

backend_data <- function(x, backend) {
  make_backends(x)[[backend]]
}

prepare_range_input <- function(fun, value.var, values, backend) {
  do.call(
    what = fun,
    args =
      list(
        x = backend_data(make_observations(value.var, values), backend),
        id.vars = id.vars,
        eclock = eclock,
        value.var = value.var,
        verbose = FALSE
      )
  )
}

prepare_age_input <- function(backend) {
  prepare_age(
    x = backend_data(make_observations("age_months", c(24, 24)), backend),
    id.vars = id.vars,
    value.var = "age_months",
    verbose = FALSE
  )
}

build_prepared_end_to_end <- function(backend, T0 = 0, T1 = 1440) {
  prepare_phoenix_data(
    T0 = T0, T1 = T1,
    fio2 = prepare_range_input(prepare_fio2, "fio2", c(0.50, 0.21), backend),
    spo2 = prepare_range_input(prepare_spo2, "spo2", c(90, 99), backend),
    mean_airway_pressure_ventilator = prepare_range_input(prepare_mean_airway_pressure_ventilator, "vent", c(0, 0), backend),
    mean_airway_pressure_hfov = prepare_range_input(prepare_mean_airway_pressure_hfov, "hfov", c(0, 0), backend),
    positive_end_expiratory_pressure = prepare_range_input(prepare_positive_end_expiratory_pressure, "peep", c(0, 0), backend),
    invasive_mechanical_ventilation_indicator =
      prepare_range_input(
        prepare_invasive_mechanical_ventilation_indicator,
        "invasive_mechanical_ventilation",
        c(1, 0),
        backend
      ),
    o2support = prepare_range_input(prepare_o2support, "o2support", c(0, 0), backend),
    dopamine = prepare_range_input(prepare_dopamine, "dopamine", c(1, 0), backend),
    mean_arterial_pressure_arterial =
      prepare_range_input(
        prepare_mean_arterial_pressure_arterial,
        "mean_arterial_pressure_arterial",
        c(50, 70),
        backend
      ),
    gcseye = prepare_range_input(prepare_gcseye, "gcseye", c(2, 4), backend),
    gcsverbal = prepare_range_input(prepare_gcsverbal, "gcsverbal", c(3, 5), backend),
    gcsmotor = prepare_range_input(prepare_gcsmotor, "gcsmotor", c(4, 6), backend),
    pupils = prepare_range_input(prepare_pupils, "pupils", c(0, 0), backend),
    platelets = prepare_range_input(prepare_platelets, "platelets", c(80, 80), backend),
    glucose = prepare_range_input(prepare_glucose, "glucose", c(160, 100), backend),
    anc = prepare_range_input(prepare_anc, "anc", c(0.4, 2.0), backend),
    creatinine = prepare_range_input(prepare_creatinine, "creatinine", c(0.7, 0.3), backend),
    bilirubin = prepare_range_input(prepare_bilirubin, "bilirubin", c(4.0, 0.5), backend),
    antimicrobials =
      prepare_range_input(prepare_antimicrobials, "antimicrobials", c(1, 1), backend),
    antiinfectioustests =
      prepare_range_input(prepare_antiinfectioustests, "antiinfectioustests", c(1, 0), backend),
    age = prepare_age_input(backend),
    verbose = FALSE
  )
}

expected_prepared_class <- function(backend) {
  if (backend == "DT" && requireNamespace("data.table", quietly = TRUE)) {
    "data.table"
  } else if (backend == "TB" &&
             requireNamespace("dplyr", quietly = TRUE) &&
             requireNamespace("tidyr", quietly = TRUE) &&
             packageVersion("dplyr") >= "1.1.0" &&
             packageVersion("tidyr") >= "1.0.0") {
    "tbl_df"
  } else {
    "data.frame"
  }
}

sort_by_encounter <- function(x) {
  x[order(x[["encounter"]]), , drop = FALSE]
}

# Invalid windows must fail validation, rather than silently returning zero
# scores or recycling endpoints across rows. Exercise every aggregation so the
# public contract also covers timepoint output and all summary methods.
assert_scoring_windows <- function(prepared, backend) {
  invalid_endpoints <- list(
    null = NULL,
    empty = numeric(),
    vector = c(0, 1),
    missing = NA_real_,
    missing_integer = NA_integer_,
    nan = NaN,
    character = "0",
    logical = FALSE,
    complex = 0 + 1i
  )
  invalid_order <- list(
    equal = c(0, 0),
    reversed = c(1440, 0),
    negative_infinite_end = c(0, -Inf)
  )

  for (method in c("cod", "olm", "ccd", "fcd", "timepoint")) {
    expect_window_error <- function(window, argument, label) {
      result <- tryCatch(
        do.call(score_prepared_phoenix_data,
                c(list(x = prepared, aggregation = method, verbose = FALSE), window)),
        error = identity
      )
      if (!inherits(result, "error") ||
          !grepl(argument, conditionMessage(result), fixed = TRUE)) {
        stop(sprintf("%s/%s: %s did not fail the expected window validation",
                     backend, method, label))
      }
    }

    for (argument in c("T0", "T1")) {
      for (label in names(invalid_endpoints)) {
        expect_window_error(
          stats::setNames(list(invalid_endpoints[[label]]), argument),
          argument,
          paste(argument, label)
        )
      }
    }
    for (start in c(-Inf, Inf)) {
      expect_window_error(list(T0 = start, T1 = Inf), "T0",
                          paste("nonfinite T0", start))
    }
    for (label in names(invalid_order)) {
      window <- stats::setNames(as.list(invalid_order[[label]]), c("T0", "T1"))
      expect_window_error(window, "T0 < T1", label)
    }

    # Both fixture encounters have their sole observation at time zero.
    # These windows include it; integer and infinite end bounds must
    # preserve the independently specified scores and infection indicators.
    valid_windows <- list(
      integer = c(0L, 1L),
      infinite_end = c(0, Inf)
    )
    for (window in valid_windows) {
      scored <- sort_by_encounter(score_prepared_phoenix_data(
        prepared, T0 = window[1L], T1 = window[2L],
        aggregation = method, verbose = FALSE
      ))
      stopifnot(
        nrow(scored) == 2L,
        identical(scored[["suspected_infection"]], c(1L, 0L)),
        isTRUE(all.equal(scored[[paste0("odss_4_", method)]], c(5, 1))),
        isTRUE(all.equal(scored[[paste0("pss_4_", method)]], c(5, 0))),
        identical(attr(scored, "T0"), window[1L]),
        identical(attr(scored, "T1"), window[2L])
      )
    }

    expect_window_error(list(T0 = -0.5, T1 = 0.5), "T0",
                        "missing evaluation row")

    # Observations at T1 are excluded; the required evaluation row at T0
    # contributes zero before any observations have occurred.
    early <- build_prepared_end_to_end(backend, T0 = -1, T1 = 0)
    excluded <- score_prepared_phoenix_data(
      early, T0 = -1, T1 = 0, aggregation = method, verbose = FALSE
    )
    score_columns <- paste0(
      c("odss_4_", "pss_4_", "sepsis_", "septic_shock_", "odss_8_", "pss_8_"),
      method
    )
    stopifnot(
      nrow(excluded) == 2L,
      all(score_columns %in% names(excluded)),
      all(excluded[["suspected_infection"]] == 0L),
      all(vapply(score_columns, function(col) all(excluded[[col]] == 0L), logical(1)))
    )
  }
}

# Threshold validation must preserve the defaults and reject invalid controls
# without coercion warnings. Expected classifications below are calculated from
# the fixture's four-organ scores (5, 1) and cardiovascular scores (1, 0).
assert_scoring_thresholds <- function(prepared, backend) {
  invalid_thresholds <- list(
    null = NULL, empty = numeric(), vector = c(2, 3),
    missing = NA_real_, missing_integer = NA_integer_, nan = NaN,
    positive_infinity = Inf, negative_infinity = -Inf,
    character = "2", logical = TRUE, complex = 2 + 1i,
    zero = 0, negative = -1, fractional = 2.5
  )
  cases <- list(
    minimum = list(sigma = 1, kappa = 1, sepsis = 1L, shock = 1L),
    defaults = list(sigma = 2, kappa = 1, sepsis = 1L, shock = 1L),
    integer = list(sigma = 2L, kappa = 1L, sepsis = 1L, shock = 1L),
    total_at_threshold = list(sigma = 5, kappa = 1, sepsis = 1L, shock = 1L),
    total_below_threshold = list(sigma = 6, kappa = 1, sepsis = 0L, shock = 0L),
    cardiovascular_below_threshold = list(sigma = 2, kappa = 2, sepsis = 1L, shock = 0L),
    equal_thresholds = list(sigma = 5, kappa = 5, sepsis = 1L, shock = 0L),
    large_whole_number = list(sigma = 2^31, kappa = 1, sepsis = 0L, shock = 0L),
    large_equal_thresholds = list(sigma = 2^31, kappa = 2^31, sepsis = 0L, shock = 0L)
  )
  for (method in c("cod", "olm", "ccd", "fcd", "timepoint")) {
    for (argument in c("sigma", "kappa")) {
      invalid <- invalid_thresholds
      if (argument == "kappa") {
        invalid$greater_than_sigma <- 3
      }
      for (label in names(invalid)) {
        warnings <- character()
        result <- withCallingHandlers(
          tryCatch(do.call(score_prepared_phoenix_data,
            c(list(x = prepared, aggregation = method, verbose = FALSE),
              stats::setNames(list(invalid[[label]]), argument))),
            error = identity),
          warning = function(w) {
            warnings <<- c(warnings, conditionMessage(w))
            invokeRestart("muffleWarning")
          }
        )
        if (!inherits(result, "error") || length(warnings) ||
            !grepl(argument, conditionMessage(result), fixed = TRUE)) {
          stop(sprintf("%s/%s: %s %s did not fail threshold validation cleanly",
                       backend, method, argument, label))
        }
      }
    }
    for (case in cases) {
      scored <- sort_by_encounter(score_prepared_phoenix_data(
        prepared, sigma = case$sigma, kappa = case$kappa,
        aggregation = method, verbose = FALSE
      ))
      stopifnot(
        isTRUE(all.equal(scored[[paste0("odss_4_", method)]], c(5, 1))),
        isTRUE(all.equal(scored[[paste0("pss_4_", method)]], c(5, 0))),
        identical(scored[[paste0("sepsis_", method)]], c(case$sepsis, 0L)),
        identical(scored[[paste0("septic_shock_", method)]], c(case$shock, 0L))
      )
    }

    # High dysfunction alone must not classify sepsis without infection.
    # Copy the object so data.table mutation cannot alter the shared fixture.
    no_infection <- unserialize(serialize(prepared, NULL))
    no_infection[["SUSPECTED_INFECTION"]][] <- 0L
    scored <- score_prepared_phoenix_data(
      no_infection, sigma = 1, kappa = 1, aggregation = method, verbose = FALSE
    )
    stopifnot(
      all(scored[[paste0("pss_4_", method)]] == 0),
      all(scored[[paste0("sepsis_", method)]] == 0L),
      all(scored[[paste0("septic_shock_", method)]] == 0L)
    )

    # Sepsis without cardiovascular dysfunction must not classify septic shock.
    no_cardiovascular <- unserialize(serialize(prepared, NULL))
    no_cardiovascular[["DOPAMINE"]][] <- 0L
    scored <- sort_by_encounter(score_prepared_phoenix_data(
      no_cardiovascular, sigma = 1, kappa = 1, aggregation = method, verbose = FALSE
    ))
    stopifnot(
      identical(scored[[paste0("sepsis_", method)]], c(1L, 0L)),
      all(scored[[paste0("septic_shock_", method)]] == 0L)
    )
  }
}

assert_end_to_end <- function(backend) {
  prepared <- build_prepared_end_to_end(backend)
  prepared <- sort_by_encounter(prepared)

  assert_scoring_windows(prepared, backend)
  assert_scoring_thresholds(prepared, backend)

  stopifnot(
    inherits(prepared, "prepared_phoenix_data"),
    inherits(prepared, expected_prepared_class(backend)),
    identical(prepared[["SUSPECTED_INFECTION"]], c(1L, 0L)),
    identical(prepared[["IMV"]], c(1L, 0L)),
    identical(prepared[["ORS"]], c(1L, 0L)),
    isTRUE(all.equal(prepared[["SFR"]], c(180, NA))),
    isTRUE(all.equal(prepared[["GCS"]], c(9, 15))),
    identical(prepared[["FIXEDPUPILS"]], c(0L, 0L))
  )

  scored <- score_prepared_phoenix_data(prepared, T0 = 0, T1 = 1440, verbose = FALSE)
  scored <- sort_by_encounter(scored)

  stopifnot(
    inherits(scored, "scored_prepared_phoenix_data"),
    inherits(scored, expected_prepared_class(backend)),
    identical(scored[["suspected_infection"]], c(1L, 0L)),
    isTRUE(all.equal(scored[["odss_4_cod"]][1], 5)),
    isTRUE(all.equal(scored[["pss_4_cod"]][1], 5)),
    isTRUE(all.equal(scored[["sepsis_cod"]][1], 1)),
    isTRUE(all.equal(scored[["septic_shock_cod"]][1], 1)),
    isTRUE(all.equal(scored[["odss_8_cod"]][1], 9)),
    isTRUE(all.equal(scored[["pss_8_cod"]][1], 9)),
    isTRUE(all.equal(scored[["odss_4_cod"]][2], 1)),
    isTRUE(all.equal(scored[["pss_4_cod"]][2], 0)),
    isTRUE(all.equal(scored[["sepsis_cod"]][2], 0)),
    isTRUE(all.equal(scored[["septic_shock_cod"]][2], 0)),
    isTRUE(all.equal(scored[["odss_8_cod"]][2], 1)),
    isTRUE(all.equal(scored[["pss_8_cod"]][2], 0))
  )

  olm <- score_prepared_phoenix_data(prepared, T0 = 0, T1 = 1440, aggregation = "olm", verbose = FALSE)
  olm <- sort_by_encounter(olm)

  ccd <- score_prepared_phoenix_data(prepared, T0 = 0, T1 = 1440, aggregation = "ccd", verbose = FALSE)
  ccd <- sort_by_encounter(ccd)

  fcd <- score_prepared_phoenix_data(prepared, T0 = 0, T1 = 1440, aggregation = "fcd", verbose = FALSE)
  fcd <- sort_by_encounter(fcd)

  timepoint <-
    score_prepared_phoenix_data(
      prepared,
      T0 = 0,
      T1 = 1440,
      aggregation = "timepoint",
      verbose = FALSE
    )
  timepoint <- sort_by_encounter(timepoint)

  stopifnot(
    isTRUE(all.equal(olm[["odss_4_olm"]][1], 5)),
    isTRUE(all.equal(olm[["pss_4_olm"]][1], 5)),
    isTRUE(all.equal(olm[["sepsis_olm"]][1], 1)),
    isTRUE(all.equal(olm[["septic_shock_olm"]][1], 1)),
    isTRUE(all.equal(olm[["odss_8_olm"]][1], 9)),
    isTRUE(all.equal(olm[["pss_8_olm"]][1], 9)),
    isTRUE(all.equal(olm[["odss_4_olm"]][2], 1)),
    isTRUE(all.equal(olm[["pss_4_olm"]][2], 0)),
    isTRUE(all.equal(olm[["sepsis_olm"]][2], 0)),
    isTRUE(all.equal(olm[["septic_shock_olm"]][2], 0)),
    isTRUE(all.equal(olm[["odss_8_olm"]][2], 1)),
    isTRUE(all.equal(olm[["pss_8_olm"]][2], 0)),
    isTRUE(all.equal(ccd[["odss_4_ccd"]][1], 5)),
    isTRUE(all.equal(ccd[["pss_4_ccd"]][1], 5)),
    isTRUE(all.equal(ccd[["sepsis_ccd"]][1], 1)),
    isTRUE(all.equal(ccd[["septic_shock_ccd"]][1], 1)),
    isTRUE(all.equal(ccd[["odss_8_ccd"]][1], 9)),
    isTRUE(all.equal(ccd[["pss_8_ccd"]][1], 9)),
    isTRUE(all.equal(ccd[["odss_4_ccd"]][2], 1)),
    isTRUE(all.equal(ccd[["pss_4_ccd"]][2], 0)),
    isTRUE(all.equal(ccd[["sepsis_ccd"]][2], 0)),
    isTRUE(all.equal(ccd[["septic_shock_ccd"]][2], 0)),
    isTRUE(all.equal(ccd[["odss_8_ccd"]][2], 1)),
    isTRUE(all.equal(ccd[["pss_8_ccd"]][2], 0)),
    isTRUE(all.equal(fcd[["odss_4_fcd"]][1], 5)),
    isTRUE(all.equal(fcd[["pss_4_fcd"]][1], 5)),
    isTRUE(all.equal(fcd[["sepsis_fcd"]][1], 1)),
    isTRUE(all.equal(fcd[["septic_shock_fcd"]][1], 1)),
    isTRUE(all.equal(fcd[["odss_8_fcd"]][1], 9)),
    isTRUE(all.equal(fcd[["pss_8_fcd"]][1], 9)),
    isTRUE(all.equal(fcd[["odss_4_fcd"]][2], 1)),
    isTRUE(all.equal(fcd[["pss_4_fcd"]][2], 0)),
    isTRUE(all.equal(fcd[["sepsis_fcd"]][2], 0)),
    isTRUE(all.equal(fcd[["septic_shock_fcd"]][2], 0)),
    isTRUE(all.equal(fcd[["odss_8_fcd"]][2], 1)),
    isTRUE(all.equal(fcd[["pss_8_fcd"]][2], 0))
  )

  timepoint_audit_columns <-
    c(
      "resp_score_timepoint",
      "card_score_timepoint",
      "vaso_score_timepoint",
      "map_score_timepoint",
      "lactate_score_timepoint",
      "neuro_score_timepoint",
      "coag_score_timepoint",
      "endo_score_timepoint",
      "immu_score_timepoint",
      "hepatic_score_timepoint",
      "renal_score_timepoint"
    )

  stopifnot(
    all(timepoint_audit_columns %in% names(timepoint)),
    eclock %in% names(timepoint),
    isTRUE(
      all.equal(
        timepoint[["card_score_timepoint"]],
        timepoint[["vaso_score_timepoint"]] +
          timepoint[["map_score_timepoint"]] +
          timepoint[["lactate_score_timepoint"]]
      )
    ),
    isTRUE(
      all.equal(
        timepoint[["odss_4_timepoint"]],
        timepoint[["resp_score_timepoint"]] +
          timepoint[["card_score_timepoint"]] +
          timepoint[["neuro_score_timepoint"]] +
          timepoint[["coag_score_timepoint"]]
      )
    ),
    isTRUE(
      all.equal(
        timepoint[["odss_8_timepoint"]],
        timepoint[["odss_4_timepoint"]] +
          timepoint[["endo_score_timepoint"]] +
          timepoint[["immu_score_timepoint"]] +
          timepoint[["hepatic_score_timepoint"]] +
          timepoint[["renal_score_timepoint"]]
      )
    ),
    identical(
      timepoint[["pss_4_timepoint"]],
      timepoint[["suspected_infection"]] * timepoint[["odss_4_timepoint"]]
    ),
    identical(
      timepoint[["pss_8_timepoint"]],
      timepoint[["suspected_infection"]] * timepoint[["odss_8_timepoint"]]
    )
  )

  missing_start <- tryCatch(
    score_prepared_phoenix_data(prepared, T0 = 1, T1 = 2,
                                aggregation = "timepoint", verbose = FALSE),
    error = identity
  )
  stopifnot(inherits(missing_start, "error"),
            grepl("prepared row at T0", conditionMessage(missing_start), fixed = TRUE))
}

invisible(lapply(c("DF", "DT", "TB"), assert_end_to_end))

################################################################################
#                                 End of File                                  #
################################################################################
