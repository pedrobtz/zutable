# The conditions zuproof raises: class `zuproof_<kind>_error`, then
# `zuproof_error`, `error` and `condition`, with any fields in `...`.
#
# - `type`: an argument of the wrong kind (`lean_source(1)`).
# - `plan`: a plan zuproof cannot read: a version it does not know, or a
#   shape version 1 does not have.
# - `unsupported`: a plan outside the Lean model: a step, an expression, a
#   vocabulary call or a type the model does not have yet.
zuproof_abort <- function(.kind, .message, ..., .call = NULL) {
  cnd <- structure(
    class = c(
      paste0("zuproof_", .kind, "_error"),
      "zuproof_error",
      "error",
      "condition"
    ),
    list(message = .message, call = .call, ...)
  )
  stop(cnd)
}

`%||%` <- function(x, y) if (is.null(x)) y else x
