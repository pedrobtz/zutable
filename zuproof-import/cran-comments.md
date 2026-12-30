## Submission

This is the first submission of zuproof. It translates a 'zutable' query
plan into 'Lean' 4 and checks the properties a user claims about the
query's result there: each claim is proven automatically, tested on random
tables with 'Plausible', or proven by hand.

The package is pure R with one import, zutable. A 'Lean' toolchain is
optional and never installed by the package on its own: without one,
`check()` stops with a classed error and `lean_source()` still writes the
'Lean' source. `install_elan()` installs one into
`tools::R_user_dir("zuproof", "cache")` only when the user calls it, and
`uninstall_elan()` removes it. Examples and tests install nothing, and the
tests that need 'Lean' skip without it.

## Test environments

The pre-submission check is the R CMD check matrix of the
pedrobtz/r-actions `r-cmd-check.yml` workflow, run with `--as-cran`:

* GitHub Actions: macOS (R release), Windows (R release and R-devel),
  Ubuntu (R release and oldrel-1).
* CRAN-like containers on R-devel: GCC 16, clang 23, ubuntu-clang, and the
  noSuggests and noLD flavours.

Alongside it, with a 'Lean' toolchain:

* `install_elan()` and the tests that run 'Lean' from R, on macOS and
  Windows.
* The 'Lean' model's own tests, and the same tests from R, on Ubuntu.
* local: macOS 15.7, R 4.6.2.

## R CMD check results

0 errors | 0 warnings | 1 note

* This is a new submission.

## Reverse dependencies

There are no reverse dependencies.
