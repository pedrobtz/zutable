#!/bin/sh
# Regenerates the golden files in tests/testthat/golden/: first the
# translated plans in lean/Golden/Gen/ (tools/golden-plans.R: zuproof's
# translator on tests/testthat/helper-golden-plans.R), then the goldens,
# the model's rows for each (lean/GenGolden.lean). Needs `lake` on the PATH
# and R with pkgload and zutable; run from anywhere.
#
#   tools/golden.sh            # rewrite the plans and the goldens
#   git diff --exit-code lean/Golden/Gen tests/testthat/golden   # what lean.yaml checks
#
# Every file is rewritten, and files no plan writes any more are removed,
# so a diff after this script is a translator or model change, or a stale
# golden.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
golden="$root/tests/testthat/golden"
cd "$root"
Rscript tools/golden-plans.R
rm -f "$golden"/core/*.txt "$golden"/vocab/*.txt "$golden"/float64/*.txt \
  "$golden"/steps/*.txt "$golden"/writer.txt
cd "$root/lean"
lake build gen_golden
lake exe gen_golden "$golden"
