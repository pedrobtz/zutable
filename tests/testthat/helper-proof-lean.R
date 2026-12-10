# Skips a test that needs a Lean toolchain: `lake` on the PATH. Packages
# that install their own toolchain extend this lookup (design D14).
skip_if_no_lean <- function() {
  if (!nzchar(Sys.which("lake"))) {
    testthat::skip("no Lean toolchain (`lake`) on the PATH")
  }
  invisible(TRUE)
}
