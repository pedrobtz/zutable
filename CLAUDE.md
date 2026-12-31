# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working
with code in this repository.

## Shared conventions

The portfolio’s shared rules (`workflow`, `r-package`, `ci`,
`native-code`, `correctness`, `assurance`) come from the
[r-skills](https://github.com/pedrobtz/r-skills) plugin’s `rules/`,
loaded at session start because of the marker above. Never copy them
here. Where this file and a shared rule disagree, this file wins for
this package. Cloud sessions do not load the plugin and run without
them.

## What this is

zutable gives R typed tables: a data.frame that always knows the name,
logical type (Arrow’s) and nullability of every column, queried through
a bracket whose named arguments are SQL’s clauses (`where`, `select`,
`by`, `having`, `order`, `limit`, `distinct`) over bare column names.
The bracket is captured and translated into typed expressions over a
closed vocabulary, so every result’s schema and every type error is
known before data is touched; the same plan runs in the package’s own
executor, over a file scan, or as SQL in DuckDB or `zuspark`. `:=`
updates existing columns in place through C. Beneath the local executor
sits a grouped kernel (group, sort, join, reduce) with a C header for
siblings. No `Imports`; `LinkingTo: zufast` from the first kernel code;
every reader and engine is in `Suggests`. It deliberately does not
invent an engine, add columns to an existing table, copy data.table’s
surface beyond the bracket and `:=`, use threads, or exceed 2³¹ − 1
rows.

Since 0.2.0 it also holds what was `zuproof`: a query’s plan translated
into Lean 4, where properties claimed of its result are proven
automatically, tested on random tables with Plausible, or proven by
hand.

The specification is
[.agents/design.md](https://pedrobtz.github.io/zutable/.agents/design.md)
(from RFC 0074) with the kernel in
[.agents/design-kernel.md](https://pedrobtz.github.io/zutable/.agents/design-kernel.md)
(from RFC 0037) and the proofs in
[.agents/design-proof.md](https://pedrobtz.github.io/zutable/.agents/design-proof.md)
(from RFC 0085, joined in design §21). They outrank this file:
`CLAUDE.md` orients, the design decides. Decisions marked (C) there are
the RFC’s and may be overturned by the maintainer; (M) are the
maintainer’s.

## Current state

Scaffolded 2026-11-16 with `create-pkg.sh` (C via `use_c()`). Stages 0
to 8 (2026-11-17) built the table, the bracket, `:=` and joins over the
reference executor; Stages 9 to 15 (2026-11-17 to 19) the kernel beneath
it, its header, consumer fixture and fuzz target; Stage 16 (2026-11-19)
the benchmark record in `.agents/benchmarks.md`, the README, the
evaluated Get started vignette and two articles under
`vignettes/articles/`; Stage 17 (2026-11-19) the assurance pass over
native coverage, fuzz reach and mutation survivors; Stage 18
(2026-11-20) the full set’s fixes; Stage 19 (2026-11-26)
`Version: 0.1.0`, `cran-comments.md` and the kernel retrospective; Stage
20 (2026-11-27) the critical review, its fixes (#104, which raised
`Depends` to R 4.2) and the CRAN review (#105). The roadmap in
`.agents/roadmap.md` takes it to v0.1.0; for now 0.1.0 includes the
kernel (design D35). 0.1.0 went to r-universe only (#1 closed
2026-12-30). v0.2.0 (#139) merges `zuproof` 0.1.0 in (design §21,
roadmap “v0.2.0 — Proofs join”): P2 (#141) moved its code, tests and
Lean library with their history and no change in behaviour, so until P3
(#142) its exports, classes, options and cache keep their `zuproof`
names. `zuproof`’s own stages are in `.agents/roadmap-proof.md`. P6
(#145) reviewed the merge, fixed its findings and set `Version: 0.2.0`
with the header’s `ZUTABLE_VERSION`.

## Versions and dependents

The current version’s parent issue is
[\#139](https://github.com/pedrobtz/zutable/issues/139) for `v0.2.0`.
Sibling packages that depend on this one before CRAN does: none. Planned
header consumers (`zucsv`, `zuxlsx`, `zudedup`, `zulm`) are listed in
design-kernel §3. zutable cannot reach CRAN before `zufast` (on CRAN
since 2026-11-16) and needs `zuarrow`’s release for its Arrow paths.

## Commands

The shared commands, and for the kernel:

``` sh
sh tools/ci/c-tests.sh                        # C tests without R, ports included
R CMD INSTALL --preclean . && Rscript tools/run-benchmarks 1e7
```

Benchmark only after `--preclean`: `load_all()` leaves `-O0` objects in
`src/` that a plain `R CMD INSTALL` reuses.

The proofs’ Lean side needs `lake` (elan in `~/.elan`; prefix
`PATH="$HOME/.elan/bin:$PATH"` when it is not on the `PATH`):

``` sh
(cd lean && lake build)       # ZuProof, the golden generator, the Lean tests
(cd lean && lake test)        # the Lean tests alone
tools/golden.sh               # regenerate lean/Golden/Gen/ and the goldens
Rscript tools/lake-timing.R   # cold and warm lake build of one query
```

A change to the model, the translator or a golden plan is followed by
`tools/golden.sh`, and the regenerated files are committed with it;
`lean.yaml` fails when they differ. The R tests find Lean as
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
does (proof D14), `~/.elan` included, so they need nothing on the
`PATH`.

## Architecture

To be written as stages land; see `.agents/design.md`. The scaffold set
up C through `use_c()`:
[src/zutable.c](https://pedrobtz.github.io/zutable/src/zutable.c)
registers the routines and
[src/numbers.c](https://pedrobtz.github.io/zutable/src/numbers.c) wraps
zufast’s number parsing and formatting (`LinkingTo: zufast`).
[src/altrep.c](https://pedrobtz.github.io/zutable/src/altrep.c) is the
sorted-values ALTREP class (D22, D46): its payload is copied before any
write when shared, and every write drops its marks.
[src/join.c](https://pedrobtz.github.io/zutable/src/join.c) is
[`grp_join()`](https://pedrobtz.github.io/zutable/reference/grp_join.md)’s
translation of `zutable/join.h`;
[`join()`](https://pedrobtz.github.io/zutable/reference/join.md) runs on
it, with the R join kept as its oracle under
`options(zutable.executor = "reference")`.
[src/reduce.c](https://pedrobtz.github.io/zutable/src/reduce.c) is
[`grp_reduce()`](https://pedrobtz.github.io/zutable/reference/grp_reduce.md)’s
translation of `zutable/reduce.h`, built again with double accumulators
by
[src/reduce-double.c](https://pedrobtz.github.io/zutable/src/reduce-double.c)
for an R without long double (`zt_long_double()` chooses); the
executor’s aggregates, `over()` and `:=` with `by` rewrite each
aggregate call into a column of per-group values (`zt_eval_groups()` in
`R/execute.R`), keeping the loop over groups as their oracle, and the
loop for an
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
node. The kernel’s header goes under `inst/include/` and `src/` stays a
thin R translation over it (design-kernel §4).

The proofs (design-proof.md §5) are R only, in `R/proof-*.R`, with no
native code: `proof-vocabulary.R` maps `zt_vocab` entries to Lean names,
`proof-translate.R`
([`lean_source()`](https://pedrobtz.github.io/zutable/reference/lean_source.md),
`lean_translate()`) folds a
[`zt_plan()`](https://pedrobtz.github.io/zutable/reference/zt_plan.md)
plan into Lean, `proof-lean-text.R` spells values and names,
`proof-rnode.R`, `proof-lean-as.R` and `proof-differential.R` translate
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
nodes and test each translation, `proof-claims.R` records claims and
writes their statements, `proof-check.R` writes the Lake project, runs
`lake` and replays counterexamples through the executor, and
`proof-toolchain.R` finds or installs elan. The Lean library `ZuProof`
is at `lean/`, outside the tarball; its Lake package, library and
executable keep the names `zuproof`, `ZuProof` and `zuproof_kernel`.

## Invariants that are easy to break

These are fixed by the design before any code exists:

- **No `Imports`.** Every sibling and engine is `Suggests`; a type whose
  vector lives in an absent sibling is a `zutable_type_error` naming it,
  never a silent degrade to double or character.
- **No route changes a table’s schema.** `:=`, `$<-`, `[[<-`, `[<-` keep
  the column set and types; `names<-` and assigning `NULL` are errors.
- **`zt_commit()` swaps column pointers and never writes into a
  vector**, so a vector shared with another object is never corrupted
  and
  [`copy()`](https://pedrobtz.github.io/zutable/reference/zutable-update.md)
  duplicates only the list. It also enforces
  [`freeze()`](https://pedrobtz.github.io/zutable/reference/zutable-update.md)
  and clears column properties.
- **Every operator has a reference implementation in R over base**,
  written first and kept as the oracle for the kernel (D29). Do not
  delete it when the C version lands.
- **The plan keeps the six lineage rules of design §8.5** from the first
  commit (resolved references, kept expressions, source identity, …),
  although lineage is not exported in 0.1.0.
- **The kernel header compiles as C11 without R under `ZT_STANDALONE`**,
  and as C++17 (design-kernel §4, §8); nothing in `src/` is an
  algorithm.
- **Errors are base-R conditions** under `zutable_error`; no `cli` or
  `rlang`. The proof code’s are `zutable_proof_<kind>_error` under
  `zutable_proof_error` and `zutable_error` (design §21), and `zt_try()`
  takes none of them for the executor’s own failure.
- **`lean/` stays out of the tarball** (`^lean$`), and nothing in
  `R CMD check` needs Lean or the network: Lean tests call
  `skip_if_no_lean()`,
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)’s
  examples are `\dontrun{}`.
- **`zt_proof_lean_rev`** (`R/proof-check.R`), the commit whose
  `ZuProof`
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  fetches, has the same `lean/` as the checkout
  (`test-proof-toolchain.R` checks it in `lean.yaml`). A pull request
  that changes `lean/` commits that change first, then moves the pin to
  that commit in a later commit; merged with a merge commit, never
  squashed.
- **The proof suite’s helpers carry `proof`** where a name could clash
  with this suite’s (`proof_duck_connect()`): helpers load in file
  order, and a namesake silently replaces the other.

## Testing

Conformance suite: none yet; DuckDB is planned as the oracle for the
emitters and vocabulary (design §14). Helpers: none yet. Runtime: none
yet.

## Continuous integration

Calls the shared r-actions workflows `r-cmd-check.yml` (profile `auto`,
plus in the full profile a Windows R-devel row, a Windows arm64 row
(only there is long double a double, \#137), an Ubuntu R 4.2 row for the
`Depends` floor (D64), `nosuggests` and `nold`; weekly on Mondays 02:41
UTC), `native-checks.yaml` (sanitizers with ASan, valgrind, lto, rchk,
analyzers, cran-special; valgrind reads `tools/valgrind.supp`, which
suppresses only findings whose top frame is in DuckDB, the test oracle,
and has 180 minutes for a cold cache), `gctorture.yaml` (step 8000 under
`full-ci` since 2026-12-30, step 100 weekly and on dispatch),
`alloc-failure.yaml` (weekly, through `tools/alloc-exercise.R`, which
must reach every native routine; its floor is R with zutable attached,
and crashes whose top frame is base R’s regex or
[`gzfile()`](https://rdrr.io/r/base/connections.html) are R’s own, as
are its errors that word a failed allocation as “could not” or “failed
to allocate”), `coverage.yml` (badge on `gh-pages`; `fail-under: 90`;
`native: true`, so it lists the C functions no test enters and the
conditions taken one way; its `native-run` sets
`ZUTABLE_DUCKDB_ICU=true`, the one leg where the DuckDB ICU time-zone
comparisons install ICU and run), `mutation.yaml` (Mull over the six C
test binaries, built with `ZT_TEST_QUICK` by
`tools/ci/mutation-build.sh`, and the fuzz driver; a survivor is real
only when no binary kills it) and `assurance.yml`
(`ungated-jobs: fail`), plus r-lib’s pkgdown workflow. Dispatch
gctorture at step 100 on the branch
(`gh workflow run gctorture.yaml --ref <branch>`) before merging a
change to `PROTECT`s. The full run sets `ZUTABLE_GCTORTURE=true`, under
which the pure-R typing sweep, the many-size sort sweeps, the kernel
differentials and the million-row tests do less, and the DuckDB
conformance tests (but the double parser’s) are skipped
(`tests/testthat/helper-0-torture.R`): the whole suite outgrew the
240-minute job by Stage 11, again by Stage 13, and at Stage 18; at Stage
20 the job’s limit rose to 360 minutes, GitHub’s maximum.
`platforms.yaml` runs `tools/ci/platform.sh` on each OS:
`check-headers`, the C tests with the fuzz target’s 20,000-input smoke
and the replay of the committed corpus (`tools/fuzz/corpus/`), the fuzz
reach over the kernel headers on macOS (`tools/fuzz/reach.sh`, floor
70%), and the consumer fixture (`tools/ci/consumer.sh`, which builds
`tools/zutabletest` against the installed header and runs it with
zutable gone from the library). `fuzz.yaml` runs the kernel’s fuzz
target (`tools/fuzz/`, without R) for 5 minutes under `full-ci` and an
hour weekly and on dispatch, seeded from the committed corpus, with
`reach-floor: 97` (over the harness’s oracle; the kernel’s reach is
`reach.sh`’s). Stages marked `full` in the roadmap: 3, 6, 10, 11, 12,
18, 19, 20.

**A push to a pull request is lean** (`R_ACTIONS_PR_CI` is `lean`, since
2026-12-31; `ci.md`, Lean PRs): one Ubuntu R CMD check and the assurance
check. Everything else waits for `full-ci`, which runs once: add it
after the last push, because the next push goes back to the lean check
with the label still on. Coverage and pkgdown never run on a pull
request: coverage is weekly on main, so a drop below its floor shows
there, and the site is built by the push after a merge.

**Every job a pull request runs finishes inside ten minutes, `full-ci`
included** (the maintainer’s rule since zukomp#235), and has a 15-minute
`timeout-minutes` there, so a slow one fails rather than hangs. The long
budgets are the schedule’s and a dispatch’s. Under `full-ci` gctorture
runs at step 8000 under an 8-minute test budget, valgrind is skipped
(123 minutes on PR \#135; `valgrind.yml` takes no test subset,
pedrobtz/r-actions#75 and \#179) and ASan runs in clang’s container
alone, beside the full R CMD check legs, cran-special and the other
full-profile extras. The weekly schedule and a dispatch run valgrind,
both ASan containers and gctorture at step 100, and a red scheduled run
files an issue (`valgrind`, `sanitizers`, `gctorture`, `fuzz`). So a
release commit, or a pull request that changes `PROTECT`s, finalizers or
external pointers, gets a dispatched full run on its branch before merge
(`gh workflow run native-checks.yaml --ref <branch>`, likewise
`gctorture.yaml`).

Tests run shuffled everywhere: `tests/testthat.R`,
`tools/ci-run-tests.R` and the Lean runs (`lean.yaml`,
`tools/ci/lean-tests.R`, \#166) print their seed, and
`ZUTABLE_TEST_SEED` replays an order.

## Vendored native code

Nothing is vendored as a file. Three sorts are ported to C from their
C++ originals, each in its own template under `inst/include/zutable/`
with the original’s notice and a list of what was altered, and in
`inst/COPYRIGHTS` and `Authors@R`: pdqsort (zlib, orlp/pdqsort at
`b1ef26a`) in `pdqsort.inc`, Vergesort (MIT, Morwenn/vergesort at
`a1a5081`) in `vergesort.inc`, ska sort (Boost 1.0, skarupke/ska_sort at
`2c14d4b`) in `skasort.inc`. `tools/ci/fetch-originals.sh` fetches the
originals at those commits, checking SHA-256, for `tests/c/ports`; a
port changes only with that test. fluxsort, crumsort and swenson/sort
are not vendored (D41).
