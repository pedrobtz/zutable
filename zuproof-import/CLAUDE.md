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

Scaffolded 2026-12-10 with `create-pkg.sh`; no R functionality yet. Stage 0
gave it its identity: a pure-R package importing `zutable`, with the CI
wiring. Stage 1, the design's go/no-go spike, said go: the Lean model of
`filter`, `project` and `aggregate` (`sum`, `count`) agrees with `zutable` on
the goldens, the automatic script proves the spike's claims, and D13 is
confirmed (design §10, D13). Stage 2 models all 52 `zt_vocab` entries
on `bool`, `int32`, `string` and `date` and checks them against both of
`zutable`'s executors, local and DuckDB; it found five `zutable` bugs
(zutable#117 to #121). The roadmap in `.agents/roadmap.md` takes it to
v0.1.0.

## Versions and dependents

The current version's parent issue is
[#1](https://github.com/pedrobtz/zuproof/issues/1) for `v0.1.0`. Sibling
packages that depend on this one: none. It depends on `zutable`, which is on
neither CRAN nor r-universe yet (`Remotes:`), and Stage 3 needs it to export
a plan accessor (request L0 in the design's §8), filed as [pedrobtz/zutable#116](https://github.com/pedrobtz/zutable/issues/116).

## Commands

The shared commands, plus `Rscript tools/ci-run-tests.R` (after
`R CMD INSTALL .`): the suite shuffled, with its seed printed.
`ZUPROOF_TEST_SEED=<seed>` replays an order.

The Lean side needs `lake` (elan in `~/.elan`; prefix
`PATH="$HOME/.elan/bin:$PATH"` when it is not on the `PATH`):

```sh
(cd lean && lake build)          # ZuProof, the generator, the Lean tests
(cd lean && lake test)           # the Lean tests alone
tools/golden.sh                  # regenerate tests/testthat/golden/
Rscript tools/lake-timing.R      # cold and warm lake build of one query
```

A change to the model or to a Lean test plan is followed by
`tools/golden.sh`, and the regenerated goldens are committed with it;
`lean.yaml` fails when they differ.

## Architecture

To be written as stages land; see `.agents/design.md`. There is no
`src/`: the scaffold's C layer was removed in Stage 0, and the design plans
none, so the package is not `compiled`.

`R/vocabulary.R` holds the vocabulary name table (design §5.3):
`vocab_lean_table`, one row per `zt_vocab` entry and signature in scope
(`entry`, `args` as `?vocabulary` writes them, `lean`), and
`vocab_lean_name(entry, types)`, which the translator (Stage 3) uses.

`lean/` is the Lake project `zuproof` (D6, D12), pinned to Lean and
Plausible `v4.36.0` (D13):

- `ZuProof/` the model: `Types` (`Ty`, the `int32` range, `Date`,
  `Failure`), `Table` (`Table`, `filter`, `project`, `aggregate`,
  `aggregateAll`, `guard`), `Zt` (the vocabulary: `Zt/Arith`, `Compare`,
  `String`, `Date`, `Aggregate`, `Cast`),
  `Lemmas` (proven once, in the `zuproof` simp set), `Tactic`
  (`zuproof_auto [q]`, the automatic script).
- `Golden/` test code: `Write` (prints tables and golden files as R
  source), `Core` (the Stage 1 test plans, their row structures and
  inputs), `Vocab` (the Stage 2 plans, one or more per vocabulary entry,
  each recording the entries it exercises).
- `GenGolden.lean` the `gen_golden` executable; `Test/` the Lean tests,
  which pass when they build.

## Invariants that are easy to break

- `lean/` is excluded from the R tarball (D6): add `^lean$` to `.Rbuildignore`
  when the directory is created, or `R CMD check` ships a Lake project.
- The package must install, and `lean_source()` must work, without `elan` or
  `lake` on the `PATH` (D9). Tests needing Lean skip without a toolchain.
- The report never shows a tested claim as proven, and its axiom list comes
  from Lean's `#print axioms`, not from `zuproof`'s own bookkeeping (§5.5, §5.7).
- `zutable`'s design document decides the semantics the Lean model follows
  (D4); a disagreement between model and executor is settled there, not by
  changing whichever side is easier.

## Testing

Golden tests (design §7): `lean/GenGolden.lean` writes, per test plan, its
inputs and the model's rows to `tests/testthat/golden/core/<plan>.txt` as R
source, and `test-golden-core.R` runs the same plan, written by hand in
`helper-golden-plans.R`, in `zutable` and compares row for row. Helpers in
`helper-golden.R`: `read_golden()`, `golden_case()`, `golden_table()`,
`golden_diff()`, `golden_diff_values()`, `expect_golden()`. They need no
Lean, so they run in every `R CMD check` leg. Lean tests live in
`lean/Test/` and run in `lean.yaml`. A new plan goes in
`lean/Golden/Core.lean` or `Vocab.lean` and `helper-golden-plans.R` under
the same name, then `tools/golden.sh`.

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
(`helper-lean.R`, skips without `lake` on the `PATH`) and `root_file()`
(`helper-runner.R`). Runtime: about fifteen seconds, most of it the
vocab goldens on both executors.

## Continuous integration

Calls the shared r-actions workflows `r-cmd-check.yml`, `coverage.yml`,
`assurance.yml` (with `ungated-jobs: fail`) and `cran-release.yml`, plus the
scaffold's own `pkgdown.yaml`. `zutable` is installed by every job from
`Remotes:` (pak, with the job's `GITHUB_PAT`). The package's own
`lean.yaml` installs elan, caches `~/.elan` and `lean/.lake`, runs
`lake build` and `lake test`, fails when `tools/golden.sh` changes the
committed goldens, and runs `tools/lake-timing.R`; it is gated by
r-actions' `changes.yml` (`skip-ci:lean` skips it).
