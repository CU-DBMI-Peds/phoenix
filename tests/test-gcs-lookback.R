library(phoenix)
source("utilities.R")

for (backend in c("DF", "DT", "TB")) {
  prepare_input <- function(fun, time, value) {
    x <- make_backends(data.frame(id = "E1", clock = time, value = value))[[backend]]
    fun(x, id.vars = "id", eclock = "clock", value.var = "value",
        verbose = FALSE)
  }

  prepared <- prepare_phoenix_data(
    gcstotal = prepare_input(prepare_gcstotal, 0, 15),
    gcseye = prepare_input(prepare_gcseye, 0, 2),
    gcsmotor = prepare_input(prepare_gcsmotor, 0, 4),
    gcsverbal = prepare_input(prepare_gcsverbal, 1000, 3),
    glucose = prepare_input(prepare_glucose, 2000, 100),
    gcs.lookback = 720, verbose = FALSE
  )

  # The reported total expires, but the recently updated verbal component
  # allows older eye and motor components to form a total. Once every source
  # is older than 720 minutes, GCS is unavailable.
  stopifnot(
    identical(prepared[["clock"]], c(0, 1000, 2000)),
    isTRUE(all.equal(prepared[["GCS"]], c(15, 9, NA)))
  )
}
