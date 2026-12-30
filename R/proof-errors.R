# The conditions the proof code raises: class `zutable_proof_<kind>_error`,
# then `zutable_proof_error`, `zutable_error`, `error` and `condition`, with
# any fields in `...` (design §21 decision 8). The kinds are the proof
# code's own: its `type`, an argument of the wrong kind, is not zutable's
# (an expression that does not type), so they stay out of
# zutable_error_kinds.
#
# - `type`: an argument of the wrong kind (`lean_source(1)`).
# - `plan`: a plan zutable cannot read: a version it does not know, or a
#   shape version 1 does not have.
# - `unsupported`: a plan outside the Lean model: a step, an expression, a
#   vocabulary call or a type the model does not have yet.
# - `claim`: a claim or assumption outside the forms of design D15, or one
#   whose expression `zutable` types as something the form cannot take.
# - `toolchain`: proof_check() found no Lean toolchain (design D14).
# - `lean`: Lean failed where zuproof expected it to work: the Lake project
#   did not build, or its output was not what zuproof writes (a bug, or a
#   toolchain zutable does not know). Fields `output` (what Lean printed)
#   and `status`.
# - `install`: install_elan() could not install: no release for this
#   platform, a failed download, a checksum that differs, or elan-init
#   failing. Field `reason`.
# - `translation`: the differential test of an r() node's translation
#   failed (design D21): R and Lean differ on an input, the R function is
#   not row-wise or fails, or Lean cannot evaluate the definition. Fields
#   `fn`, `definition`, `node`, `reason` ("differs", "not row-wise",
#   "R error", "lean"), `input` and the outputs (`r_output`,
#   `lean_output`, `reversed_output`) or `r_error`, `output`.
# - `r`: R code the query runs (an r() node's) raised an error of its own
#   on an input proof_check() ran it on. Never raised: kept in the report, as
#   the claim's `r_error`, the input having no result (zt_try()). Fields
#   `parent`, the condition, and `input`, the tables.
zt_proof_abort <- function(.kind, .message, ..., .call = NULL) {
  cnd <- structure(
    class = c(
      paste0("zutable_proof_", .kind, "_error"),
      "zutable_proof_error",
      "zutable_error",
      "error",
      "condition"
    ),
    list(message = .message, call = .call, ...)
  )
  stop(cnd)
}
