library(phoenix)
source("utilities.R")

for (backend in c("DF", "DT", "TB")) {
  input <- function(fun, times, values) {
    x <- make_backends(data.frame(id = rep("E1", length(times)),
                                  clock = times, value = values))[[backend]]
    fun(x, id.vars = "id", eclock = "clock", value.var = "value",
        verbose = FALSE)
  }
  lac <- input(prepare_lactate, -1, 12)
  am <- input(prepare_antimicrobials, -1, 1)
  mb <- input(prepare_antiinfectioustests, -1, 1)
  assemble <- function(...) prepare_phoenix_data(
    lactate = lac, antimicrobials = am, antiinfectioustests = mb,
    verbose = FALSE, ...
  )

  at_start <- assemble(T0 = 0, T1 = 60)
  stopifnot(identical(at_start[["clock"]], c(-1, 0)),
            identical(at_start[["LACTATE"]], c(12, 12)),
            identical(at_start[["SUSPECTED_INFECTION"]], c(1L, 1L)))

  with_glucose <- prepare_phoenix_data(
    lactate = lac, antimicrobials = am, antiinfectioustests = mb,
    glucose = input(prepare_glucose, 1, 100), T0 = 0, T1 = 60,
    verbose = FALSE
  )
  stopifnot(identical(with_glucose[["clock"]], c(-1, 0, 1)))

  at_end <- assemble(T0 = 0, T1 = 60, evaluation.times = c(0, 60))
  stopifnot(identical(at_end[["clock"]], c(-1, 0, 60)),
            identical(at_end[["LACTATE"]], c(12, 12, 12)))

  for (method in c("cod", "olm", "ccd", "fcd", "timepoint")) {
    for (prepared in list(at_start, with_glucose, at_end)) {
      scored <- score_prepared_phoenix_data(
        prepared, T0 = 0, T1 = 60, aggregation = method, verbose = FALSE
      )
      stopifnot(identical(scored[[paste0("odss_4_", method)]],
                          rep(2L, nrow(scored))),
                identical(scored[[paste0("sepsis_", method)]],
                          rep(1L, nrow(scored))),
                identical(scored[[paste0("septic_shock_", method)]],
                          rep(1L, nrow(scored))))
      if (method == "timepoint") {
        stopifnot(!any(scored[["clock"]] == 60),
                  any(scored[["clock"]] == 0))
      }
    }
  }

  for (bad in list(NULL, numeric(), NA_real_, NaN, Inf, -Inf,
                   -1, 61, "0", 60)) {
    err <- tryCatch(assemble(T0 = 0, T1 = 60, evaluation.times = bad),
                    error = identity)
    stopifnot(inherits(err, "error"))
  }
  for (window in list(list(T0 = -Inf, T1 = 60),
                      list(T0 = 0, T1 = 0),
                      list(T0 = 60, T1 = 0))) {
    err <- tryCatch(do.call(assemble, window), error = identity)
    stopifnot(inherits(err, "error"))
  }
  stopifnot(identical(assemble(T0 = 0, T1 = 60,
                              evaluation.times = c(0, 0))[["clock"]], c(-1, 0)))

  boundary_raw <- make_backends(data.frame(
    id = c("E1", "E2"), clock = c(-360, -361), value = c(12, 12)
  ))[[backend]]
  boundary_lac <- prepare_lactate(
    boundary_raw, id.vars = "id", eclock = "clock", value.var = "value",
    verbose = FALSE
  )
  boundary <- prepare_phoenix_data(
    lactate = boundary_lac, T0 = 0, T1 = 60, verbose = FALSE
  )
  at_zero <- boundary[boundary[["clock"]] == 0, ]
  at_zero <- at_zero[order(at_zero[["id"]]), ]
  stopifnot(identical(at_zero[["id"]], c("E1", "E2")),
            isTRUE(all.equal(at_zero[["LACTATE"]], c(12, NA))))

  age_raw <- make_backends(data.frame(id = "E3", value = 24))[[backend]]
  age_only_encounter <- prepare_age(
    age_raw, id.vars = "id", value.var = "value", verbose = FALSE
  )
  with_age <- prepare_phoenix_data(
    lactate = boundary_lac, age = age_only_encounter,
    T0 = 0, T1 = 60, verbose = FALSE
  )
  extra <- with_age[with_age[["id"]] == "E3", ]
  stopifnot(nrow(extra) == 1L, identical(extra[["clock"]], 0),
            is.na(extra[["LACTATE"]]), identical(extra[["AGE"]], 24))
}
