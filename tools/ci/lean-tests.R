# The Lean tests from R, for tools/ci/platform.sh: with the elan
# install_elan() installed (ZUTABLE_ELAN_HOME), a missing toolchain made a
# failure (ZUTABLE_LEAN_REQUIRED). A file, not Rscript -e: Rscript on
# Windows hands its -e expression to a shell, which reads `|` as a pipe.
# Shuffled, with the seed printed; ZUTABLE_TEST_SEED replays an order (#166).
stopifnot(identical(zutable:::lean_toolchain()$source, "ZUTABLE_ELAN_HOME"))
seed <- suppressWarnings(as.integer(Sys.getenv("ZUTABLE_TEST_SEED")))
if (is.na(seed)) {
  seed <- as.integer(Sys.time()) %% 100000L
}
cat("test order seed:", seed, "(ZUTABLE_TEST_SEED to replay)\n")
set.seed(seed)
testthat::test_local(
  filter = "^proof-(translate-lean|claims|same|axioms|lean-as|proofs|toolchain|install|helper-lean|runner|manual)$",
  stop_on_failure = TRUE,
  shuffle = TRUE
)
