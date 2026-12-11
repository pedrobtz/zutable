# The conditions zuproof raises: class `zuproof_<kind>_error`, then
# `zuproof_error`, `error` and `condition`, with any fields in `...`.
#
# - `type`: an argument of the wrong kind (`lean_source(1)`).
# - `plan`: a plan zuproof cannot read: a version it does not know, or a
#   shape version 1 does not have.
# - `unsupported`: a plan outside the Lean model: a step, an expression, a
#   vocabulary call or a type the model does not have yet.
# - `claim`: a claim or assumption outside the forms of design D15, or one
#   whose expression `zutable` types as something the form cannot take.
# - `toolchain`: check() found no Lean toolchain (design D14).
# - `lean`: Lean failed where zuproof expected it to work: the Lake project
#   did not build, or its output was not what zuproof writes (a bug, or a
#   toolchain zuproof does not know). Fields `output` (what Lean printed)
#   and `status`.
# - `install`: install_elan() could not install: no release for this
#   platform, a failed download, a checksum that differs, or elan-init
#   failing. Field `reason`.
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
