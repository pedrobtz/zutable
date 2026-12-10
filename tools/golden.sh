#!/bin/sh
# Regenerates the golden files in tests/testthat/golden/ from the Lean model
# (lean/GenGolden.lean). Needs `lake` on the PATH; run from anywhere.
#
#   tools/golden.sh            # rewrite the goldens
#   git diff --exit-code tests/testthat/golden   # what lean.yaml checks
#
# Every file is rewritten, and files no plan writes any more are removed,
# so a diff after this script is a model change or a stale golden.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
golden="$root/tests/testthat/golden"
rm -f "$golden"/core/*.txt "$golden"/vocab/*.txt "$golden"/writer.txt
cd "$root/lean"
lake build gen_golden
lake exe gen_golden "$golden"
