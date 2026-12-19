#' Prepare Discrete Observation, Intervention, Event, and Test Inputs for
#' Phoenix Scoring
#'
#' Functions for checking the basic structure and values for Phoenix inputs with
#' fixed allowable values.
#'
#' The input data is expected to be in a "long" format with \code{id.vars}
#' (examples: hospital id, patient id, encounter id). A column for reporting the
#' amount of time from admission, \code{eclock}
#' ('encounter clock'; generally expected to be in minutes with 0 being the encounter start).
#' \code{value.var} denotes the reported values for the input of interest.
#'
#' These functions validate against input-specific fixed allowable values such
#' as \code{c(0, 1)} for indicators or the known score sets for GCS
#' components/subscores. End users are not expected to change those allowable
#' values.
#'
#' Phoenix scoring expects each \code{x[[c(id.vars, eclock)]]} combination to
#' be unique for an input. These functions check this assumption and aggregate
#' duplicate observations, if needed, using the
#' \code{tie.breaker} method.
#'
#' These functions validate observations at their recorded time. Carry-forward
#' and look-back windows are applied later by \code{\link{prepare_phoenix_data}}
#' when inputs are assembled.
#' For \code{prepare_antimicrobials()} and \code{prepare_antiinfectioustests()},
#' only positive event rows are returned. Zero rows are validated and included
#' when resolving same-time duplicates, then removed. An all-zero input returns
#' a valid zero-row prepared object.
#'
#' Default values are based on the values used when building the Phoenix
#' criteria, see Sanchez-Pinto, Bennett, DeWitt, Russell, et al. (2024).
#'
#' @inheritParams prepare_variable
#'
#' @references See reference details in \code{\link{phoenix-package}} or by calling
#' \code{citation('phoenix')}.
#'
#' @seealso The longitudinal workflow vignette:
#' \code{vignette("longitudinal-preparation-and-scoring", package = "phoenix")}.
#'
#' @examples
#'
#' # Systemic milrinone
#' head(subset(phx, variable == "systemic_vasoactive_milrinone") )
#'
#' milrinone <-
#'  prepare_milrinone(
#'    x = subset(phx, variable == "systemic_vasoactive_milrinone"),
#'    id.vars = "encounter_id",
#'    eclock = "encounter_clock",
#'    value.var = "value"
#'   )
#'
#' head(milrinone)
#' str(milrinone)
#'
#' # Convert oxygen flow to the binary non-invasive oxygen-support indicator.
#' o2support_input <- subset(phx, variable == "oxygen_flow")
#' o2support_input[["value"]] <- as.integer(o2support_input[["value"]] > 0)
#'
#' o2support <- prepare_o2support(
#'   x = o2support_input,
#'   id.vars = "encounter_id",
#'   eclock = "encounter_clock",
#'   value.var = "value"
#' )
#' head(o2support)
#'
#' @name prepare_inputs_discrete
NULL

#' @rdname prepare_inputs_discrete
#' @export
prepare_invasive_mechanical_ventilation_indicator <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: respiratory EHR input VENT, used in eq:imv-conditions to construct IMV.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "VENT",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_invasive_mechanical_ventilation_indicator", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_o2support <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: respiratory EHR input \otwosupport; used in eq:imv-conditions-part2 and eq:ors.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "O2SUPPORT",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_o2support", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_dobutamine <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: cardiovascular EHR input Dobutamine; used in eq:vasoactive-medications and eq:vasos.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "DOBUTAMINE",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_dobutamine", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_dopamine <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: cardiovascular EHR input Dopamine; used in eq:vasoactive-medications and eq:vasos.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "DOPAMINE",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )

  class(rtn) <- c("phoenix_prepared_dopamine", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_epinephrine <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: cardiovascular EHR input Epinephrine; used in eq:vasoactive-medications and eq:vasos.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "EPINEPHRINE",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_epinephrine", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_milrinone <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: cardiovascular EHR input Milrinone; used in eq:vasoactive-medications and eq:vasos.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "MILRINONE",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_milrinone", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_norepinephrine <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: cardiovascular EHR input Norepinephrine; used in eq:vasoactive-medications and eq:vasos.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "NOREPINEPHRINE",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_norepinephrine", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_vasopressin <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: cardiovascular EHR input Vasopressin; used in eq:vasoactive-medications and eq:vasos.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "VASOPRESSIN",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_vasopressin", class(rtn))
  rtn
}


#' @rdname prepare_inputs_discrete
#' @export
prepare_gcseye <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: neurological EHR input \gcs{eye}; used in eq:gcs and eq:gcs-components.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "GCSEYE",
      valid.values = c(1, 2, 3, 4),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_gcseye", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_gcsmotor <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: neurological EHR input \gcs{motor}; used in eq:gcs and eq:gcs-components.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "GCSMOTOR",
      valid.values = c(1, 2, 3, 4, 5, 6),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_gcsmotor", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_gcsverbal <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: neurological EHR input \gcs{verbal}; used in eq:gcs and eq:gcs-components.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "GCSVERBAL",
      valid.values = c(1, 2, 3, 4, 5),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_gcsverbal", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_gcstotal <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: neurological EHR input \gcs{total}; used in eq:gcs.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "GCSTOTAL",
      valid.values = c(3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_gcstotal", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_pupilleft <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: left pupil input used by prepare_phoenix_data() to construct FIXEDPUPILS for eq:pupils.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "PUPILLEFT",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_pupilleft", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_pupilright <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: right pupil input used by prepare_phoenix_data() to construct FIXEDPUPILS for eq:pupils.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "PUPILRIGHT",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_pupilright", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_pupils <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: neurological EHR input Pupils; used in eq:pupils.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "PUPILS",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  class(rtn) <- c("phoenix_prepared_pupils", class(rtn))
  rtn
}

keep_positive_events <- function(x) {
  id.vars <- attr(x, "id.vars")
  eclock <- attr(x, "eclock")
  x <- phxdft_subset(x, i = which(x[["value"]] == 1L))
  attr(x, "id.vars") <- id.vars
  attr(x, "eclock") <- eclock
  x
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_antimicrobials <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: suspected-infection antimicrobial input; used in eq:suspected-infection.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "ANTIMICROBIALS",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  rtn <- keep_positive_events(rtn)
  class(rtn) <- c("phoenix_prepared_antimicrobials", class(rtn))
  rtn
}

#' @rdname prepare_inputs_discrete
#' @export
prepare_antiinfectioustests <-
  function(
    x,
    id.vars,
    eclock,
    value.var,
    tie.breaker = max,
    verbose = getOption("phoenix_verbose", interactive())
  ) {
  # TeX: suspected-infection infectious-test input; used in eq:suspected-infection.
  rtn <-
    prepare_variable(
      x = x,
      id.vars = id.vars,
      value.var = value.var,
      variable.name = "ANTIINFECTIOUSTESTS",
      valid.values = c(0, 1),
      eclock = eclock,
      tie.breaker = tie.breaker,
      verbose = verbose
    )
  rtn <- keep_positive_events(rtn)
  class(rtn) <- c("phoenix_prepared_antiinfectioustests", class(rtn))
  rtn
}
