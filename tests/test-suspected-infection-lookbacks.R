library(phoenix)
source("utilities.R")

for (backend in c("DF", "DT", "TB")) {
  raw <- function(times, values) {
    make_backends(data.frame(id = rep("E1", length(times)),
                             clock = times, value = values))[[backend]]
  }
  prep <- function(fun, times, values) {
    fun(raw(times, values), id.vars = "id", eclock = "clock",
        value.var = "value", verbose = FALSE)
  }
  mb <- prep(prepare_antiinfectioustests, 0, 1)
  am <- prep(prepare_antimicrobials, 10, 1)
  glucose <- prep(prepare_glucose, 20, 100)
  assemble <- function(...) prepare_phoenix_data(
    antiinfectioustests = mb, antimicrobials = am, glucose = glucose,
    verbose = FALSE, ...
  )

  # Separate limits determine whether the evidence overlaps at minute 10.
  # Once it does, later expiry does not reverse suspected infection.
  default <- assemble()
  short_mb <- assemble(mb.lookback = 9)
  boundary_mb <- assemble(mb.lookback = 10)
  short_am <- assemble(am.lookback = 9)
  boundary_am <- assemble(am.lookback = 10)
  stopifnot(
    identical(default[["SUSPECTED_INFECTION"]], c(0L, 1L, 1L)),
    identical(short_mb[["SUSPECTED_INFECTION"]], c(0L, 0L, 0L)),
    identical(boundary_mb[["SUSPECTED_INFECTION"]], c(0L, 1L, 1L)),
    identical(short_am[["SUSPECTED_INFECTION"]], c(0L, 1L, 1L)),
    identical(boundary_am[["SUSPECTED_INFECTION"]], c(0L, 1L, 1L))
  )

  # Defaults expire evidence after 1440 minutes. The lower boundary is
  # inclusive: an observation 1440 minutes old is still available.
  old_mb <- prep(prepare_antiinfectioustests, -2000, 1)
  at_zero_am <- prep(prepare_antimicrobials, 0, 1)
  at_zero_glucose <- prep(prepare_glucose, 0, 100)
  old <- prepare_phoenix_data(
    antiinfectioustests = old_mb, antimicrobials = at_zero_am,
    glucose = at_zero_glucose, verbose = FALSE
  )
  stopifnot(identical(old[["SUSPECTED_INFECTION"]], c(0L, 0L)))
  unlimited <- prepare_phoenix_data(
    antiinfectioustests = old_mb, antimicrobials = at_zero_am,
    glucose = at_zero_glucose, mb.lookback = Inf, verbose = FALSE
  )
  stopifnot(identical(unlimited[["SUSPECTED_INFECTION"]], c(0L, 1L)))

  no_mb_events <- prep(prepare_antiinfectioustests, c(0, 20), c(0, 0))
  no_mb <- prepare_phoenix_data(
    antiinfectioustests = no_mb_events, antimicrobials = am,
    glucose = glucose, verbose = FALSE
  )
  stopifnot(nrow(no_mb_events) == 0L,
            all(no_mb[["SUSPECTED_INFECTION"]] == 0L))

  # The helpers remove zero rows, so they cannot cancel earlier positive
  # evidence. At minute 2000 both streams have expired, but infection
  # established at minute 10 remains.
  mb_with_zero <- prep(prepare_antiinfectioustests, c(0, 20), c(1, 0))
  am_with_zero <- prep(prepare_antimicrobials, c(10, 30), c(1, 0))
  stopifnot(nrow(mb_with_zero) == 1L, nrow(am_with_zero) == 1L)
  lasting <- prepare_phoenix_data(
    antiinfectioustests = mb_with_zero,
    antimicrobials = am_with_zero,
    glucose = prep(prepare_glucose, c(20, 30, 2000), c(100, 100, 100)),
    verbose = FALSE
  )
  stopifnot(
    identical(lasting[["clock"]], c(0, 10, 20, 30, 2000)),
    isTRUE(all.equal(lasting[["ANTIINFECTIOUSTESTS"]], c(1, 1, 1, 1, 0))),
    isTRUE(all.equal(lasting[["ANTIMICROBIALS"]], c(0, 1, 1, 1, 0))),
    identical(lasting[["SUSPECTED_INFECTION"]], c(0L, 1L, 1L, 1L, 1L)),
    isTRUE(all.equal(lasting[["SUSPECTED_INFECTION_eclock"]], c(NA, 10, 10, 10, 10)))
  )

  for (argument in c("mb.lookback", "am.lookback")) {
    for (bad in list(-1, NA_real_, NaN, "10", c(1, 2))) {
      args <- stats::setNames(list(bad), argument)
      err <- tryCatch(do.call(assemble, args), error = identity)
      stopifnot(inherits(err, "error"))
    }
  }

  # Evidence can precede T0 and carry into T, but a positive row before T0
  # alone does not establish infection. A row exactly at T1 is excluded.
  for (method in c("cod", "olm", "ccd", "fcd", "timepoint")) {
    before_t0 <- score_prepared_phoenix_data(
      default, T0 = 20, T1 = 21, aggregation = method, verbose = FALSE
    )
    before_t1 <- score_prepared_phoenix_data(
      default, T0 = 10, T1 = 20, aggregation = method, verbose = FALSE
    )
    stopifnot(identical(before_t0[["suspected_infection"]], 1L),
              identical(before_t1[["suspected_infection"]], 1L))

    later <- score_prepared_phoenix_data(
      lasting, T0 = 2000, T1 = 2001, aggregation = method, verbose = FALSE
    )
    stopifnot(identical(later[["suspected_infection"]], 1L))

    no_row_in_window <- score_prepared_phoenix_data(
      default, T0 = 21, T1 = 22, aggregation = method, verbose = FALSE
    )
    if (method == "timepoint") {
      stopifnot(nrow(no_row_in_window) == 0L)
    } else {
      stopifnot(identical(no_row_in_window[["suspected_infection"]], 0L))
    }
    old_score <- score_prepared_phoenix_data(
      old, T0 = 0, T1 = 1, aggregation = method, verbose = FALSE
    )
    stopifnot(identical(old_score[["suspected_infection"]], 0L))

    only_at_t1 <- prepare_phoenix_data(
      antiinfectioustests = prep(prepare_antiinfectioustests, 20, 1),
      antimicrobials = prep(prepare_antimicrobials, 20, 1),
      glucose = glucose, verbose = FALSE
    )
    excluded <- score_prepared_phoenix_data(
      only_at_t1, T0 = 10, T1 = 20, aggregation = method, verbose = FALSE
    )
    if (method == "timepoint") {
      stopifnot(nrow(excluded) == 0L)
    } else {
      stopifnot(identical(excluded[["suspected_infection"]], 0L))
    }
  }
}
