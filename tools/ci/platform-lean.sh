#!/usr/bin/env bash
# The Lean part of the per-OS checks of .github/workflows/platforms.yaml,
# joined from zuproof: bash tools/ci/platform-lean.sh <macos|windows|ubuntu>,
# from the package root. tools/ci/platform.sh calls it on the schedule and
# a dispatch only: it took 12 to 20 minutes a leg in zuproof (macOS 14.3,
# Windows 15.8 and 21.6 on 2026-12-23 and 28), past the ten minutes a pull
# request may take, and lean.yaml runs the same Lean tests on Linux on
# every pull request. set -e names the step that failed.
#
# proof_check() runs `lake` as a subprocess (roadmap Stage 4, design §5.8, D14),
# and paths and process handling differ on macOS and Windows. On each OS:
# install zutable, install elan with install_elan() (the real download,
# checked against the SHA-256 the package records, into zutable's cache
# and nowhere else), then run the Lean tests from R with that toolchain,
# a missing one made a failure. The tests build lean/, run proof_check() in a
# cache directory with a space and letters beyond ASCII, and run the
# translator's Lean tests. Full profile only.
set -euo pipefail
os="${1:?usage: platform-lean.sh <macos|windows|ubuntu>}"

echo "::group::Install zutable"
R CMD INSTALL .
echo "::endgroup::"

echo "::group::install_elan() on $os"
# On failure, everything elan-init printed, as bytes into a file the shell
# prints, not only the error's summary.
tmp="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
init_log="${tmp//\\//}/elan-init.log"
rm -f "$init_log"
# Rscript crashed on Windows given an -e expression spanning lines (it
# hands the expression to a shell), so each is one line, with no `|`.
if ! ZUTABLE_INIT_LOG="$init_log" Rscript -e 'tryCatch(zutable::install_elan(), zutable_proof_install_error = function(e) { writeBin(charToRaw(paste(c(sprintf("status: %s", format(e$status)), e$output), collapse = "\n")), Sys.getenv("ZUTABLE_INIT_LOG")); stop(e) })'; then
  if [ -f "$init_log" ]; then
    echo "elan-init printed:"
    cat -v "$init_log" | awk '!seen[$0]++'
  else
    echo "install_elan() stopped before elan-init's output was recorded"
  fi
  exit 1
fi
# Where install_elan() put it, from the package itself, so the path cannot
# drift from install_elan()'s (#178).
elan_home="$(Rscript -e 'cat(normalizePath(zutable:::elan_dir(), winslash = "/", mustWork = TRUE))')"
echo "elan home: $elan_home"
# It wrote under zutable's cache only: elan's default home is untouched.
test ! -e "$HOME/.elan"
echo "::endgroup::"

echo "::group::The Lean tests, from R"
ZUTABLE_ELAN_HOME="$elan_home" ZUTABLE_LEAN_REQUIRED=true Rscript tools/ci/lean-tests.R
echo "::endgroup::"
