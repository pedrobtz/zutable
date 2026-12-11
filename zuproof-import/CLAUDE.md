# CLAUDE.md

<!-- markdownlint-disable-next-line MD013 -->
This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Shared conventions

<!-- r-skills: shared-rules -->

The portfolio's shared rules (`workflow`, `r-package`, `ci`, `correctness`,
`assurance`) come from the [r-skills](https://github.com/pedrobtz/r-skills)
plugin's `rules/`, loaded at session start because of the marker above. Never
copy them here. Where this file and a shared rule disagree, this file wins for
this package. Cloud sessions do not load the plugin and run without them.

## What this is

`zuproof` translates a `zutable` query plan into Lean 4 and checks properties
the user claims about it there: proven automatically, tested on random tables
with Plausible, or proven by hand. Its only input is a `zutable` plan, never
arbitrary R; it is not a query engine (queries run in `zutable`) and not a
proof-assistant front end. Dependencies: `Imports: zutable` only. A Lean
toolchain is optional: without one the package still exports Lean sources.

The specification is [`.agents/design.md`](.agents/design.md), adopted from
RFC 0085 and accepted 2026-12-10 (decisions D1 to D15). It outranks this
file: `CLAUDE.md` orients, the design decides.

## Current state

Scaffolded 2026-12-10 with `create-pkg.sh`. Stage 0
gave it its identity: a pure-R package importing `zutable`, with the CI
wiring. Stage 1, the design's go/no-go spike, said go: the Lean model of
`filter`, `project` and `aggregate` (`sum`, `count`) agrees with `zutable` on
the goldens, the automatic script proves the spike's claims, and D13 is
confirmed (design §10, D13). Stage 2 models all 52 `zt_vocab` entries
on `bool`, `int32`, `string` and `date` and checks them against both of
`zutable`'s executors, local and DuckDB; it found five `zutable` bugs
(zutable#117 to #121). Stage 3 exports `lean_source()`, the translator
from `zutable::zt_plan()`'s plan to Lean (design §5.2); the golden plans
are now its output, and a Lean test runs each against `zutable`. Stage 4
exports `claim()`, `assume()` and `check()` (design §5.4 to §5.8, D15):
`check()` writes a Lake project in the cache directory, proves each claim
with the automatic script or tests it with Plausible, and replays a
counterexample through `zutable`; and `install_elan()` and
`uninstall_elan()` (D14). Stage 5a adds `float64` (D16, D20): its
vocabulary and keys on `Float`, the exact reading over `Rat` beside it,
tier 1 on both, and the axioms of each proof from `#print axioms` in the
report. The roadmap in `.agents/roadmap.md` takes it to v0.1.0.

## Versions and dependents

The current version's parent issue is
[#1](https://github.com/pedrobtz/zuproof/issues/1) for `v0.1.0`. Sibling
packages that depend on this one: none. It depends on `zutable`, which is on
neither CRAN nor r-universe yet (`Remotes:`). Its plan accessor,
`zutable::zt_plan()` (request L0 in the design's §8, `zutable` D65,
[pedrobtz/zutable#116](https://github.com/pedrobtz/zutable/issues/116)),
is what the translator reads.

## Commands

The shared commands, plus `Rscript tools/ci-run-tests.R` (after
`R CMD INSTALL .`): the suite shuffled, with its seed printed.
`ZUPROOF_TEST_SEED=<seed>` replays an order.

The Lean side needs `lake` (elan in `~/.elan`; prefix
`PATH="$HOME/.elan/bin:$PATH"` when it is not on the `PATH`):

```sh
(cd lean && lake build)          # ZuProof, the generator, the Lean tests
(cd lean && lake test)           # the Lean tests alone
tools/golden.sh                  # regenerate lean/Golden/Gen/ and tests/testthat/golden/
Rscript tools/lake-timing.R      # cold and warm lake build of one query
```

`tools/golden.sh` needs R with `pkgload` and `zutable` too: it first runs
`tools/golden-plans.R`, the translator on the golden plans. A change to the
model, the translator or a golden plan is followed by `tools/golden.sh`,
and the regenerated files are committed with it; `lean.yaml` fails when
they differ. The translator's Lean test runs from R:
`PATH="$HOME/.elan/bin:$PATH" Rscript -e 'devtools::test(filter = "translate-lean")'`.

The R tests find Lean as `check()` does (D14): the option
`zuproof.elan_home` or `ZUPROOF_ELAN_HOME`, `ELAN_HOME`, `lake` on the
`PATH`, `~/.elan`, then `install_elan()`'s directory, so with elan in
`~/.elan` they need nothing on the `PATH`. `bash tools/ci/platform.sh
<os>` is what the platform legs run (it installs elan into zuproof's cache
with `install_elan()`; run it on a scratch machine, not here).

## Architecture

To be written as stages land; see `.agents/design.md`. There is no
`src/`: the scaffold's C layer was removed in Stage 0, and the design plans
none, so the package is not `compiled`.

`R/vocabulary.R` holds the vocabulary name table (design §5.3):
`vocab_lean_table`, one row per `zt_vocab` entry and signature in scope
(`entry`, `args` as `?vocabulary` writes them, `lean`, `t` the types a
`T` ranges over, `widen` for a mixed `int32` and `float64` signature),
and `vocab_lean_match(entry, types)` and `vocab_lean_name()` to look a
call up, with the translator's lists of aggregates, `int32`-checked
entries, casts, `date_trunc()` units and `vocab_float_only` (the
definitions the exact reading refuses).

The translator (design §5.2), Stage 3:

- `R/translate.R`: `lean_source(q, schema)`, exported, checks its
  arguments, calls `zutable::zt_plan()` and writes `lean_file()` of
  `lean_translate(plan, name)`. `lean_translate()` is the entry point the
  later stages and the golden tools use: it refuses an unknown plan
  version, then folds over the nodes, dispatching on `kind`
  (`lean_filter()`, `lean_project()`, `lean_aggregate_step()`), and
  translates expressions in `lean_expr()` (column, literal, call; calls in
  `lean_call()` and `lean_aggregate_call()`). Each reading of `float64`
  (`lean_reading()`, "float" or "exact", Stage 5a) is one fold: a plan
  whose steps compute or carry a `float64` gets the exact one too, in
  `namespace Exact` (`noncomputable section`), with `exactRow<n>` mapping
  an input row through `ZuProof.float64_exact`, or a `-- No exact
  reading` comment and `exact_refusal` (kind `exact`). A `float64` key
  groups on `Float` by `Zt.key64`, its column the group's first value. It
  returns the namespace's lines, the vocabulary entries the plan calls,
  its input and result row structures, and `exact`.
- `R/lean-text.R`: how values and names are spelled in Lean, from bits and
  code points (`lean_value()`, `lean_string()`, `lean_ident()`,
  `lean_fields()`, `lean_cell()`, `lean_rat()` a double as an exact
  rational from its bits), and `lean_tokens`, the identifier-like
  tokens of Lean v4.36.0 (a Lean test checks the list).
- `R/errors.R`: `zuproof_abort()`, conditions of class
  `zuproof_<kind>_error` and `zuproof_error`: `type`, `plan`,
  `unsupported`, and from Stage 4 `claim`, `toolchain`, `lean` (Lean
  failed, or printed what zuproof cannot read; fields `output`, `status`)
  and `install` (field `reason`).

Claims and checking (design §5.4 to §5.8), Stage 4:

- `R/claims.R`: `claim()` and `assume()` record into `claims_registry` by
  the name the query is passed by. `claim_typed()` has `zutable` type a
  claim's arguments, as the last `project` of `q(...)[, .(...)]`;
  `claims_lean()` writes the statements (D15: `p r = some true`, keys as
  `Nodup` of an `Option` tuple, NOT NULL columns and assumptions as
  hypotheses; on `Float` a `float64` key through `Zt.key64`, and each form
  again on the exact reading, or the refusal); `claim_eval()` is D15's
  `isTRUE()` in R.
- `R/check.R`: `check()` writes the project
  (`R_user_dir("zuproof", "cache")/project`, a query's modules under
  `Checks/Q<md5 of its name>/`: `Query`, `Claims`, `ProofN`, `ExactN`,
  `TestN`), runs `lake build` per proof (`ProofN` on `Float`, then
  `ExactN` on the exact reading), `lake lean` per test, reads the
  `#zuproof` lines `ZuProof.Sample.report` prints, replays a
  counterexample through `zutable` (`check_replay()`), and returns a
  `zuproof_report` (statuses `proven`, `tested`, `false`, `unknown`; per
  proven claim its `reading` and `axioms`, per claim with no exact reading
  `refused`).
- `R/axioms.R`: `axioms_read()`, the set `#print axioms` printed for a
  theorem (each proof file prints its own, after `end <ns>`), and how the
  report lists it (`axioms_beyond_lean()`, `axioms_describe()`, the
  gloss of `ZuProof.float64_exact`).
- `R/rsource.R`: reads the tables Lean prints as R source, accepting only
  what `ZuProof.RSource` writes.
- `R/toolchain.R`: the lookup (`lean_toolchain()`), `lake_run()` (working
  directory the project, `ELAN_HOME` and `LAKE_CACHE_DIR` set and restored
  by `local_envvars()`), and `install_elan()` with the pinned elan release
  and its SHA-256s.

`lean/` is the Lake project `zuproof` (D6, D12), pinned to Lean and
Plausible `v4.36.0` (D13):

- `ZuProof/` the model: `Float64` (D16: `axiom float64_exact`, the class
  `F64` of the two readings of `float64`, `Float` and `Rat`, with
  `zutable`'s `NaN` rules, R's rounding and `Float64.key`), `Types` (`Ty`,
  the `int32` range, `Date`,
  `Failure`), `Row` (`Cell`, `Column`, the class `Row`), `Table` (`Table`,
  `filter`, `project`, `aggregate`, `aggregateAll`, `aggregateHaving`,
  `aggregateAllHaving`, `groups`, `guard`, `firstFail`), `Zt` (the
  vocabulary: `Zt/Arith`, `Compare`,
  `String`, `Date`, `Aggregate`, `Cast`, `Float64`, the last generic over
  the reading),
  `Lemmas` (proven once, in the `zuproof` simp set), `Tactic`
  (`zuproof_auto [q]`, the automatic script), `RSource` (tables printed as
  R source, for goldens and counterexamples), `Sample` (Plausible's random
  tables and the `#zuproof` lines `check()` reads). `ZuProof` imports
  Plausible.
- `Golden/` test code: `Write` (golden files as R source, re-exporting
  `ZuProof.RSource`; `TPlan`, a translated plan as the generator runs it), `Core`,
  `Vocab` and `Float64` (the input tables of the Stage 1, 2 and 5a
  plans), `Gen/Core`, `Gen/Vocab` and `Gen/Float64` (the plans, generated
  by `tools/golden-plans.R`: never edit them).
- `GenGolden.lean` the `gen_golden` executable; `Test/` the Lean tests,
  which pass when they build (`Test/Float`: the kernel computes IEEE
  rounding, so a law axiom on `float64_exact` would prove `False`, D16).

## Invariants that are easy to break

- `lean/` is excluded from the R tarball (D6): add `^lean$` to `.Rbuildignore`
  when the directory is created, or `R CMD check` ships a Lake project.
- The package must install, and `lean_source()` must work, without `elan` or
  `lake` on the `PATH` (D9). Tests needing Lean skip without a toolchain.
- The report never shows a tested claim as proven, and its axiom list comes
  from Lean's `#print axioms`, not from `zuproof`'s own bookkeeping (§5.5, §5.7).
  Until Stage 5a it lists no axioms at all.
- Nothing installs from `check()`, tests or examples (D14). Tests that
  look for a toolchain isolate `HOME`, `ELAN_HOME` and `PATH`
  (`local_no_toolchain()`), never this machine's `~/.elan`.
- `zutable`'s design document decides the semantics the Lean model follows
  (D4); a disagreement between model and executor is settled there, not by
  changing whichever side is easier.

## Testing

Golden tests (design §7): the plans are written once, in
`helper-golden-plans.R`; `tools/golden-plans.R` translates them into
`lean/Golden/Gen/`, `lean/GenGolden.lean` writes, per plan, its inputs and
the model's rows to `tests/testthat/golden/core/<plan>.txt` as R source,
and `test-golden-core.R` runs the same plan in `zutable` and compares row
for row. Helpers in
`helper-golden.R`: `read_golden()`, `golden_case()`, `golden_table()`,
`golden_diff()`, `golden_diff_values()`, `expect_golden()`. They need no
Lean, so they run in every `R CMD check` leg. Lean tests live in
`lean/Test/` and run in `lean.yaml`. A new plan goes in
`helper-golden-plans.R`, with its inputs in `lean/Golden/Vocab.lean`
(`inputsFor`) when the general ones do not suit it, then `tools/golden.sh`.

Stage 2 adds `golden/vocab/` and three tests: `test-golden-vocab.R`
(model vs the local executor, and the `int32` limit), `test-golden-duckdb.R`
(core and vocab goldens through `zutable`'s SQL emitter on DuckDB; skips
without `duckdb` or `DBI`), and `test-vocab-table.R` (the name table vs
`zutable`'s `?vocabulary` page and the goldens). `helper-duckdb.R` reaches
`zutable`'s internal `zt_sql_expr()` with `getFromNamespace()`, by the
maintainer's choice (design §7), and only there. `helper-golden-known.R`
lists the disagreements filed in `zutable`: the comparisons leave them out,
and each has a test that skips naming its issue and fails once it is fixed,
so remove the entry with the fix. `helper-vocab.R` reads the
`?vocabulary` page. The suite runs
shuffled everywhere (`tests/testthat.R` sets `shuffle = TRUE` and prints the
seed), so a test never relies on another's leftovers, and a function defined
at file scope in a test file is not there for the others: put shared code in
`tests/testthat/helper-*.R`. Helpers: `skip_if_no_lean()`
(`helper-lean.R`, skips without `lake` on the `PATH`, fails instead with
`ZUPROOF_LEAN_REQUIRED=true`) and `root_file()` (`helper-runner.R`).

Stage 3 adds `test-translate.R` (snapshots of the Lean source of the plans
in `helper-translate.R`, the refusals and their classes, and the value and
name writers, also under a hostile locale and options) and
`test-translate-lean.R` (Lean test: every golden plan and snapshot plan,
translated, compiled and run by Lean on golden inputs, compared with
`zutable`'s local executor; `helper-lean-run.R` runs `lake env lean` on a
generated file).

Stage 4 adds `test-claims.R` (recording, refusals, the Lean text under a
hostile locale, the counterexample reader; Lean: proven, tested, false
with the counterexample replayed through `zutable`, unknown, and D15's
forms decided alike by R and Lean), `test-toolchain.R` (the lookup with
fake `lake`s, a recording `lake` for what `lake_run()` passes, `check()`
in a cache path with a space and `é`) and `test-install.R`
(`install_elan()` on a local fixture archive, no network). Helpers:
`local_no_toolchain()` and `fake_lake()` (`helper-lean.R`),
`local_check_env()` (`helper-check.R`: the cache under `tempdir()`,
`zuproof.lean_path` at `lean/`). Runtime: about twenty seconds without
Lean, most of it the vocab goldens on both executors, and about three
minutes more with it, most of that the claims project's first build.

Stage 5a adds `golden/float64/` and `test-golden-float64.R` (the
`float64` vocabulary against the local executor; the same goldens on
DuckDB and through the translator's Lean test), `test-axioms.R`
(`axioms_read()` on recorded outputs; Lean: fixture proofs against
`Lean.collectAxioms`, design §1's claim proven under `float64_exact`
alone, a `float64` key proven on `Float` with no axiom, assumptions as
hypotheses of the exact reading) and, in
`test-claims.R`, the `sqrt()` refusal and the wider random pool. A
golden run muffles base R's own warnings (`golden_run()`): zutable raises
none, and R's `^` warns on `(-Inf)^1e300` while giving the model's value.

## Continuous integration

Calls the shared r-actions workflows `r-cmd-check.yml`, `coverage.yml`,
`assurance.yml` (with `ungated-jobs: fail`) and `cran-release.yml`, plus the
scaffold's own `pkgdown.yaml`. `zutable` is installed by every job from
`Remotes:` (pak, with the job's `GITHUB_PAT`). The package's own
`lean.yaml` installs elan, caches `~/.elan` and `lean/.lake`, runs
`lake build` and `lake test`, sets up R, fails when `tools/golden.sh`
changes the committed `lean/Golden/Gen/` or goldens, runs
the Lean tests from R (`test-translate-lean.R`, `test-claims.R`,
`test-axioms.R`, `test-toolchain.R`) with `ZUPROOF_LEAN_REQUIRED=true`, and runs
`tools/lake-timing.R`; it is gated by
r-actions' `changes.yml` (`skip-ci:lean` skips it). `platforms.yaml`
calls r-actions' `platforms.yml` on macOS and Windows, full profile only:
`tools/ci/platform.sh <os>` installs zuproof, installs elan with
`install_elan()` and runs the same Lean tests from R on that OS.
