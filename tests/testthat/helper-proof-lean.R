# Skips a test that needs a Lean toolchain: `lake` on the PATH. Packages
# that install their own toolchain extend this lookup (design D14). With
# ZUPROOF_LEAN_REQUIRED=true (lean.yaml) a missing toolchain fails the test
# instead, so a CI step meant to run the Lean tests cannot pass by skipping.
skip_if_no_lean <- function() {
  if (!nzchar(Sys.which("lake"))) {
    if (identical(Sys.getenv("ZUPROOF_LEAN_REQUIRED"), "true")) {
      testthat::fail("no Lean toolchain (`lake`) on the PATH")
    }
    testthat::skip("no Lean toolchain (`lake`) on the PATH")
  }
  invisible(TRUE)
}
