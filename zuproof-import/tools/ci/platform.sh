#!/usr/bin/env bash
# The per-OS checks of .github/workflows/platforms.yaml (r-actions'
# platforms.yml): bash tools/ci/platform.sh <macos|windows|ubuntu>, from the
# package root, with R_ACTIONS_PROFILE set. set -e names the step that
# failed.
#
# check() runs `lake` as a subprocess (roadmap Stage 4, design §5.8, D14),
# and paths and process handling differ on macOS and Windows. On each OS:
# install zuproof, install elan with install_elan() (the real download,
# checked against the SHA-256 the package records, into zuproof's cache
# and nowhere else), then run the Lean tests from R with that toolchain,
# a missing one made a failure. The tests build lean/, run check() in a
# cache directory with a space and letters beyond ASCII, and run the
# translator's Lean tests. Full profile only.
set -euo pipefail
os="${1:?usage: platform.sh <macos|windows|ubuntu>}"

if [ "${R_ACTIONS_PROFILE:-full}" != full ]; then
  echo "The Lean platform checks run in the full profile only."
  exit 0
fi

echo "::group::Install zuproof"
R CMD INSTALL .
echo "::endgroup::"

echo "::group::install_elan() on $os"
# On failure, everything elan-init printed, not only the error's summary.
Rscript -e '
  tryCatch(
    zuproof::install_elan(),
    zuproof_install_error = function(e) {
      writeLines(c("elan-init printed:", e$output))
      stop(e)
    }
  )'
elan_home="$(Rscript -e 'cat(normalizePath(file.path(tools::R_user_dir("zuproof", "cache"), "elan"), winslash = "/"))')"
echo "elan home: $elan_home"
# It wrote under zuproof's cache only: elan's default home is untouched.
test ! -e "$HOME/.elan"
echo "::endgroup::"

echo "::group::The Lean tests, from R"
ZUPROOF_ELAN_HOME="$elan_home" ZUPROOF_LEAN_REQUIRED=true Rscript -e '
  tc <- zuproof:::lean_toolchain()
  stopifnot(identical(tc$source, "ZUPROOF_ELAN_HOME"))
  testthat::test_local(
    filter = "translate-lean|claims|toolchain|install|helper-lean",
    stop_on_failure = TRUE
  )'
echo "::endgroup::"
