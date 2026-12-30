# The Lean tests from R, for tools/ci/platform.sh: with the elan
# install_elan() installed (ZUPROOF_ELAN_HOME), a missing toolchain made a
# failure (ZUPROOF_LEAN_REQUIRED). A file, not Rscript -e: Rscript on
# Windows hands its -e expression to a shell, which reads `|` as a pipe.
stopifnot(identical(zutable:::lean_toolchain()$source, "ZUPROOF_ELAN_HOME"))
testthat::test_local(
  filter = "^proof-(translate-lean|claims|same|axioms|lean-as|proofs|toolchain|install|helper-lean|runner|manual)$",
  stop_on_failure = TRUE
)
