# zuproof: roadmap

Status: draft 2026-12-10. Implements [design.md](design.md).
Target: v0.1.0, the first release: on r-universe only, since `zutable` is
not on CRAN and `Remotes:` stays; CRAN once `zutable` is there (see
[Stage 10](#stage-10--v010-readiness)).
Tracking: [v0.1.0 (zuproof#1)](https://github.com/pedrobtz/zuproof/issues/1), with
one sub-issue per stage.

## Stages

<!-- markdownlint-disable MD013 -->
| Stage | Title | CI | Issue | Pull request | Done |
| --- | --- | --- | --- | --- | --- |
| 0 | [Package identity](#stage-0--package-identity) | quick | [#2](https://github.com/pedrobtz/zuproof/issues/2) | [#15](https://github.com/pedrobtz/zuproof/pull/15) | 2026-12-10 |
| 1 | [Spike: model core and golden harness](#stage-1--spike-model-core-and-golden-harness) | quick | [#3](https://github.com/pedrobtz/zuproof/issues/3) | [#16](https://github.com/pedrobtz/zuproof/pull/16) | 2026-12-10 |
| 2 | [Vocabulary model and the DuckDB oracle](#stage-2--vocabulary-model-and-the-duckdb-oracle) | full | [#4](https://github.com/pedrobtz/zuproof/issues/4) | [#17](https://github.com/pedrobtz/zuproof/pull/17) | 2026-12-10 |
| 3 | [Plan translator](#stage-3--plan-translator) | quick | [#5](https://github.com/pedrobtz/zuproof/issues/5) | [#18](https://github.com/pedrobtz/zuproof/pull/18) | 2026-12-10 |
| 4 | [Claims, automatic and tested tiers, the report](#stage-4--claims-automatic-and-tested-tiers-the-report) | full | [#6](https://github.com/pedrobtz/zuproof/issues/6) | [#19](https://github.com/pedrobtz/zuproof/pull/19) | 2026-12-11 |
| 5a | [float64 and axioms](#stage-5a--float64-and-axioms) | quick | [#7](https://github.com/pedrobtz/zuproof/issues/7) | [#23](https://github.com/pedrobtz/zuproof/pull/23) | 2026-12-11 |
| 5b | [User translations for r()](#stage-5b--user-translations-for-r) | quick | [#20](https://github.com/pedrobtz/zuproof/issues/20) | [#24](https://github.com/pedrobtz/zuproof/pull/24) | 2026-12-11 |
| 6 | [Joins, distinct, sort, limit, and same()](#stage-6--joins-distinct-sort-limit-and-same) | quick | [#8](https://github.com/pedrobtz/zuproof/issues/8) | [#25](https://github.com/pedrobtz/zuproof/pull/25) | 2026-12-11 |
| 7 | [Risk example end to end](#stage-7--risk-example-end-to-end) | quick | [#9](https://github.com/pedrobtz/zuproof/issues/9) | [#30](https://github.com/pedrobtz/zuproof/pull/30) | 2026-12-11 |
| 8 | [Assurance](#stage-8--assurance) | quick | [#10](https://github.com/pedrobtz/zuproof/issues/10) | [#31](https://github.com/pedrobtz/zuproof/pull/31) | 2026-12-11 |
| 9 | [Full CI](#stage-9--full-ci) | full | [#11](https://github.com/pedrobtz/zuproof/issues/11) | [#32](https://github.com/pedrobtz/zuproof/pull/32) | 2026-12-11 |
| 10 | [v0.1.0 readiness](#stage-10--v010-readiness) | full | [#12](https://github.com/pedrobtz/zuproof/issues/12) | [#33](https://github.com/pedrobtz/zuproof/pull/33) | 2026-12-11 |
| 11 | [Review](#stage-11--review) | full | [#13](https://github.com/pedrobtz/zuproof/issues/13) | [#70](https://github.com/pedrobtz/zuproof/pull/70), [#71](https://github.com/pedrobtz/zuproof/pull/71), [#73](https://github.com/pedrobtz/zuproof/pull/73), [#74](https://github.com/pedrobtz/zuproof/pull/74) | 2026-12-23 |
<!-- markdownlint-enable MD013 -->

Two kinds of test run throughout. **Golden tests** compare `zutable`'s
results with rows the Lean model computed. The rows are committed under
`tests/testthat/golden/`, so these tests run in every `R CMD check` leg
without Lean. **Lean tests** need a toolchain and skip without one. They
run in the package's own `lean.yaml` workflow, which also regenerates the
goldens and fails if they differ from the committed ones.

## Stage 0 — Package identity

**Issue.** [#2](https://github.com/pedrobtz/zuproof/issues/2), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `quick`.

**Goal.** A pure-R package skeleton with its real identity, its dependency
on `zutable`, and the CI and assurance wiring every later stage builds on.

**Work.**

- `DESCRIPTION`: real Title, Description and `Authors@R` (`aut`, `cre`,
  `cph`); `Imports: zutable (>= 0.1.0)` with `Remotes: pedrobtz/zutable`,
  since `zutable` is on neither CRAN nor r-universe yet; `testthat (>= 3.2.0)`.
- Remove the scaffold's C layer (`src/`, `useDynLib`): the design plans no
  `src/`, so the package is not `compiled`.
- `.Rbuildignore`: add `^lean$` (D6) and `^tools$`.
- `R-CMD-check` caller: add the `{"os": "windows-latest", "r": "devel"}`
  runner row.
- `assurance.yml` caller with `ungated-jobs: fail`; `.agents/assurance.md`
  as drafted with this roadmap.
- Test runner: `tools/ci-run-tests.R`, which runs the suite shuffled, prints
  its seed and runs with coverage on; the workflows call it.
- A skip helper `skip_if_no_lean()` in `tests/testthat/helper-lean.R`.

**Tests.**

- Suite order independence: the shuffled runner with a printed seed, in
  `tools/ci-run-tests.R`.
- `skip_if_no_lean()`: skips with `PATH` emptied (`withr::local_envvar`),
  in `tests/testthat/test-helper-lean.R`.

**Exit criteria.**

- `R CMD check` passes on the quick r-actions profile, with no `src/`.
- `assurance.yml` passes on the pull request.
- Every check of the quick profile finishes in under five minutes on the
  pull request.
- `DESCRIPTION` has no scaffold placeholder text.

**Deviations.**

- The test runner's shuffle and seed live in `tests/testthat.R`, not in
  `tools/ci-run-tests.R`: r-actions' `coverage.yml` and `R CMD check` run the
  installed `tests/testthat.R` and have no input for another runner, so one
  copy keeps the order replayed locally the order CI ran. `tools/ci-run-tests.R`
  sets the working directory and sources it; coverage is switched on by
  `coverage.yml`, not by the runner.
- `.agents/assurance.md`: the Kinds prose no longer puts non-kind words in
  backticks, which the check reads as kinds.
- `Imports: zutable` is used through `@importFrom zutable is_zutable`, so the
  dependency is not an unused-import NOTE before Stage 3 uses it.

**Design.** [§3](design.md#3-scope), [D6](design.md#11-decisions) and
[D9](design.md#11-decisions).

## Stage 1 — Spike: model core and golden harness

**Issue.** [#3](https://github.com/pedrobtz/zuproof/issues/3), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `quick`.

**Goal.** Decide go or no-go. Either a minimal Lean model agrees with
`zutable` on golden tables, one claim is proven by the automatic script and
`lake build` from R is fast enough, or the package stops here with the
reason recorded in the design.

**Work.**

- `lean/`: a Lake project `zuproof`, library `ZuProof` (D12), with a pinned
  `lean-toolchain` and the dependencies D13 fixes (core and Plausible). Types
  `int32`, `string` and `bool`; `Table` as `List (Row s)`; `filter`,
  `project`, and `aggregate` with `sum` and `count`. `sum` of `int32` gives
  `float64` in `zutable`, so `float64` is in the model from here, as `Float`,
  compared with a tolerance (§7).
- **The golden harness, before the code it checks:** a Lean executable
  `lean/GenGolden.lean` that evaluates a fixed set of test plans on
  generated tables (`NA`, empty, single-row, duplicate keys, ties) and
  writes inputs and expected rows to `tests/testthat/golden/` as JSON, with
  the seed and Lean version in each file. Test plans are written by hand on
  both sides until Stage 3 has a translator.
- `tools/golden.sh`: regenerates the goldens.
- `.github/workflows/lean.yaml`, gated by `changes` per the shared CI
  rules: installs elan, caches `.lake`, runs `lake build`, regenerates the
  goldens and fails on a diff, then runs the Lean tests.
- A timing script that runs `lake build` of a one-query project from R,
  cold and warm. Its numbers go into the design next to D13.

**Tests.**

- Model vs `zutable`'s local executor on every golden case (reference
  implementation, row for row), in `tests/testthat/test-golden-core.R`.
- Goldens fresh: regenerated equal to committed, in `lean.yaml`.
- One known-true claim proven by the automatic script, and one known-false
  claim not proven, in `lean/Test/Spike.lean`.

**Exit criteria.**

- The golden comparison passes in the quick `R CMD check`, and fails when
  one committed expected row is edited by hand.
- `lean.yaml` is green and finishes in under five minutes with a warm cache.
- The design records go or no-go and the cold and warm `lake build` times,
  and confirms or reopens D13.

**Deviations.**

- The goldens are R source (`tests/testthat/golden/**/*.txt`, one `list()`
  expression each, read with `parse()`), not JSON: base R reads them, so
  the golden tests run in every `R CMD check` leg, `noSuggests` included,
  with no new dependency (2026-12-10; design §7).
- The generator also writes `tests/testthat/golden/writer.txt`, values whose
  R spelling the suite knows, so the writer has an oracle of its own.
- The automatic script gained a `grind` step and takes the query's
  definitions to unfold, `zuproof_auto [q]` (2026-12-10; design §5.5).
- `lean.yaml` also runs the timing script, so the measurement is repeated
  in CI.

**Design.** [§5.1](design.md#51-the-lean-model-of-zutable),
[§7](design.md#7-validating-the-model-against-zutable) and
[§10 step 1](design.md#10-roadmap) of design.md.

## Stage 2 — Vocabulary model and the DuckDB oracle

**Issue.** [#4](https://github.com/pedrobtz/zuproof/issues/4), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `full — first Suggests guard (duckdb): nosuggests must see the
golden tests skip cleanly, and later stages extend these tests`.

**Goal.** Every `zt_vocab` entry on `bool`, `int32`, `string` and `date`
has a Lean definition with its NA rule, a golden case, and agreement with
both of `zutable`'s executors.

**Work.**

- `date` in the model; one `Zt` definition per vocabulary entry in scope,
  with its NA rule (D46 in `zutable`).
- The vocabulary name table of §5.3, in `R/`.
- Goldens for every entry, including `int32` overflow at the range ends.
- The DuckDB comparison: the same golden plans through `zutable`'s SQL
  emitter on `duckdb` (`Suggests`), skipped without it.

**Tests.**

- Each in-scope vocabulary entry: the model vs the local executor, in
  `tests/testthat/test-golden-vocab.R`.
- Each in-scope vocabulary entry: the model vs the DuckDB emitter, in
  `tests/testthat/test-golden-duckdb.R`.
- Name table coverage: every `zt_vocab` entry on the four types is mapped,
  in `tests/testthat/test-vocab-table.R`.
- The `int32` range limit: overflow errors at `±2147483647 ± 1`, the same in
  the model and in `zutable`, in `tests/testthat/test-golden-vocab.R`.

**Exit criteria.**

- The four tests exist, compare against the oracles named, and fail when
  one model definition is altered.
- A disagreement found between the model and `zutable` is filed in
  `zutable` or fixed in the model, decided by `zutable`'s design (D4).
- A full-profile run is green on the pull request.

**Deviations.**

- The DuckDB comparison calls `zutable`'s internal emitter,
  `zt_sql_expr()`, through `utils::getFromNamespace()` in the test helpers
  only, by the maintainer's choice of 2026-12-10, until `zutable` exports
  an entry point (its emitters are After 0.1.0 there); the tests skip
  naming the function if it goes. `zutable` has no plan-level emitter, so
  the helper composes one `SELECT` per plan step around the emitted
  expressions (design §7).
- `zt_vocab` is not exported: the name table's coverage test reads
  `zutable`'s `?vocabulary` page through `tools::Rd_db()` (design §5.3).
- Every one of the 52 entries has a signature in scope, so all are
  modelled, `sqrt`, `exp`, `log`, `^`, `/` and `mean` with Lean's `Float`.
- CI: the R-CMD-check caller gains `pre-install: Rscript
  tools/ci-binaries.R`, binaries of duckdb and the other Suggests from
  cran.r-universe.dev on the R-devel Linux legs, where duckdb alone would
  build from source for about 45 minutes; `clang23` went from 5m14s on the
  Stage 1 pull request to 2m21s. `nosuggests: true` and `nold: true` turn
  on the two legs the full profile skipped until now; `nosuggests` is this
  stage's reason for `full`.
- Five disagreements were found and filed in `zutable` (zutable#117 to zutable#121);
  their cases are skipped, naming the issue, by a test that fails once
  the issue is fixed (design §7).

**Design.** [§5.1](design.md#51-the-lean-model-of-zutable),
[§5.3](design.md#53-where-the-vocabularys-lean-names-live) and
[§7](design.md#7-validating-the-model-against-zutable).

## Stage 3 — Plan translator

**Issue.** [#5](https://github.com/pedrobtz/zuproof/issues/5), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `quick`.

**Goal.** `lean_source()` turns a `zutable` query into a Lean definition
that compiles and computes what `zutable` computes.

**Work.**

- Prerequisite: request L0, a plan accessor, filed as
  [pedrobtz/zutable#116](https://github.com/pedrobtz/zutable/issues/116) and
  merged into `zutable`. The stage starts when it is on `zutable`'s default
  branch. Met 2026-12-10: `zutable::zt_plan(x, schema)`, `zutable` D65,
  merged by its PR zutable#122.
- The translator: a fold over the plan with one model function per node
  and one `Zt` name per vocabulary call; `lean_source()` (§5.2).
- Golden plans from Stages 1 and 2 now translated, not written by hand.

**Tests.**

- Translation snapshots of a fixed set of plans, in
  `tests/testthat/test-translate.R`.
- Generated source compiles, and evaluates on golden inputs to what
  `zutable` returns (bytes the other side received), in
  `tests/testthat/test-translate-lean.R` (Lean test).
- A plan with a node outside the model is refused with a classed error
  naming the node, in `tests/testthat/test-translate.R`.

**Exit criteria.**

- The three tests exist and compare against the oracles named.
- `lean_source()` runs with no toolchain installed (D9).

**Deviations.**

- `having` is translated, as the brief for this stage asked, which the
  Work list did not name: `ZuProof.aggregateHaving` and
  `aggregateAllHaving` in the model, following `zutable` D52 as amended
  for its zutable#123 (PR zutable#125), with goldens `having`, `having_all`,
  `group_overflow`, `chain` and `keys`. The DuckDB test helper composes
  chained brackets and `having` (design §7).
- Refused besides the nodes of Stage 6: windows and `r()` expressions,
  `date_trunc()` units the model lacks, and `upper()` and `lower()` of a
  constant beyond ASCII, the Stage 2 open points (design §5.2).
- The golden generator's plans are the translator's output
  (`lean/Golden/Gen/`, written by `tools/golden-plans.R`); the hand-written
  Lean plans and row structures of Stages 1 and 2 are gone, and
  `lean/Test/Spike.lean` states its claims about the translated plans.
  `lean.yaml` sets up R for it and runs `test-translate-lean.R` with a
  missing toolchain made a failure.
- `zutable` folds `sum()` of a constant at plan time (`sum(1L)` is `1L`),
  filed as [zutable#126](https://github.com/pedrobtz/zutable/issues/126);
  the translator follows the plan (design §5.2).

**Design.** [§5.2](design.md#52-from-plan-to-lean) and
[§8 L0](design.md#8-requests-to-zutable).

## Stage 4 — Claims, automatic and tested tiers, the report

**Issue.** [#6](https://github.com/pedrobtz/zuproof/issues/6), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `full — first code that runs lake as a subprocess: paths and
process handling on macOS and Windows, checked by tools/ci/platform.sh legs
that install elan; every later stage runs through it`.

**Goal.** `claim()`, `assume()` and `check()` work for row-level, key and
total claims, through tier 1 (automatic script) and tier 2 (Plausible), and
the report never shows a tested claim as proven.

**Work.**

- `claim()`, `assume()`, `check()`; claim translation (§5.4) in the forms
  D15 fixes.
- The Lake project writer in the cache directory; toolchain lookup,
  `install_elan()` and `uninstall_elan()` as D14 fixes (§5.8).
- The tactic script; Plausible with `NA`, empty groups, duplicate keys and
  ties; counterexamples read back as R data frames.
- The report (§5.7, without user axioms yet).
- `tools/ci/platform.sh` with one step per OS that installs elan and runs
  the Lean tests, under `platforms.yml`, full profile only.

**Tests.**

- Known-true claims reach "proven", in `tests/testthat/test-claims.R`.
- Known-false claims: the counterexample, run through `zutable`, violates
  the claim (round trip), in `tests/testthat/test-claims.R`.
- Claims the script cannot close reach "tested", never "proven", in
  `tests/testthat/test-claims.R`.
- `check()` without a toolchain stops with a classed error, while
  `lean_source()` works, in `tests/testthat/test-toolchain.R`.
- Toolchain lookup order: each source in D14 found with the ones before it
  absent, in `tests/testthat/test-toolchain.R`.
- `install_elan()`: refuses a download whose checksum differs, writes only
  under `R_user_dir()` (redirected to `tempdir()` in tests), and
  `uninstall_elan()` leaves nothing behind, in
  `tests/testthat/test-install.R` with a local fixture, no network.
- D15 claim forms: each claim evaluated by `isTRUE()` in R on golden
  results agrees with Lean's `decide` on the same rows; `anyDuplicated()`
  with two arguments and aggregates inside `p` are refused, in
  `tests/testthat/test-claims.R`.
- Cache directory paths with spaces and non-ASCII characters, in
  `tests/testthat/test-toolchain.R` (on the platform legs).

**Exit criteria.**

- The tests exist, compare against the oracles named, and the round-trip
  test fails when the counterexample reader drops a row.
- A full-profile run, platform legs included, is green on the pull request.

**Deviations.**

- The writer of tables as R source moved from `Golden.Write` into the
  library, `ZuProof.RSource`, since `check()` prints counterexamples with
  it; `Golden.Write` re-exports it and the goldens are unchanged.
  `ZuProof` now imports Plausible (`ZuProof.Sample`, the random tables),
  so `lean_source()` keeps seven more of its tokens out of Lean names.
- Tier 2 tests a claim on `run`, the result `zutable` gives, and tier 1
  proves it on `query`; inputs that do not meet the hypotheses are
  discarded, and a check where Plausible gives up on them reports
  `unknown`, a fourth status (design §5.5).
- Until Stage 10 pins a release tag, `check()`'s project requires
  `ZuProof` from `main`, or from a local copy of `lean/` named by the
  option `zuproof.lean_path` or `ZUPROOF_LEAN_PATH`, which the tests and
  CI use (design §5.8).
- Claims on `float64` columns are refused with the rest of the `float64`
  vocabulary until Stage 5a (D8), so the vignette's claims are about
  `desk`; `install_elan()` also installs the pinned Lean toolchain, so the
  first `check()` downloads no more (design D14).
- The platform legs run on macOS and Windows; Linux runs the same Lean
  tests in `lean.yaml` on every pull request.

**Design.** [§5.4](design.md#54-claims),
[§5.5](design.md#55-three-tiers-of-checking),
[§5.7](design.md#57-the-report-and-its-axioms) and
[§5.8](design.md#58-running-lean-from-r).

## Stage 5a — float64 and axioms

**Issue.** [#7](https://github.com/pedrobtz/zuproof/issues/7), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `quick`.

**Goal.** `float64` claims are proven on `Float` where they do not look at
values, and otherwise over exact rationals under `ZuProof.float64_exact`
(D16); the report lists the axioms each proof rests on, as Lean prints
them; a claim beyond the exact reading is refused on that claim alone
(D20).

Stage 5 was split on 2026-12-11 (D24), after it stopped before it was
built; the analysis is on
[#7](https://github.com/pedrobtz/zuproof/issues/7).

**Work.**

- The `float64` vocabulary, keys and claims un-refused. The translator
  writes, beside the `Float` query, its exact reading over `Rat` (D13),
  with inputs read through `axiom ZuProof.float64_exact : Float → Rat`, a
  reading with no laws (D16).
- Tier 1 on a `float64` query: the `Float` query as it is first, then
  the exact reading.
- `sqrt`, `exp`, `log` and `^` in a claim's exact reading: the refusal,
  a `zuproof_unsupported_error` condition naming the call, recorded on
  that claim and printed in the report; tier 1 skipped, tier 2 run;
  `check()` goes on with the other claims (D20).
- `ZuProof.Sample.float64`'s pool widened to `NaN`, both infinities, `-0`
  and large values (D20).
- `#print axioms` run on each proven claim, parsed as a set, every axiom
  listed except `propext`, `Classical.choice` and `Quot.sound` (so
  `sorryAx` and `native_decide`'s axioms show); `ZuProof.float64_exact`
  printed with its gloss, "float64 read as exact rationals: no rounding,
  NaN or infinities" (design §5.7).
- A Lean test that the kernel proves `2^53 + 1 = 2^53` on `Float`, so a
  law axiom never returns (D16).
- The `#print axioms` row of `.agents/assurance.md` filled.

**Tests.**

- `#print axioms` parsing: fixture proofs with no axiom beyond Lean's
  own, one, several, `sorryAx` and a `native_decide` axiom, against the
  sets Lean prints (test vectors, compared as sets), in
  `tests/testthat/test-axioms.R` (Lean test, with recorded outputs for the
  parser alone).
- D16: the non-negativity claim of design §1 is proven, and its report
  lists `ZuProof.float64_exact` with its gloss and nothing else beyond
  Lean's own, in `tests/testthat/test-axioms.R`.
- A claim on a `float64` query that does not look at its values (one row
  per key) is proven on `Float` with no axiom listed, in
  `tests/testthat/test-axioms.R`.
- No law axiom: `decide` proves `Float.ofInt (2^53 + 1) = Float.ofInt
  (2^53)` (IEEE rounding as the test vector), in `lean/Test/Float.lean`.
- A claim over `sqrt()`: refused on that claim with the call named, tier 2
  run, and the other claims of the same `check()` proven, in
  `tests/testthat/test-claims.R`.
- The wider pool: a `float64` claim false only on `NaN` or an infinity is
  found `false` by tier 2, and the counterexample, replayed through
  `zutable`, violates it (round trip), in `tests/testthat/test-claims.R`.

**Exit criteria.**

- The tests exist, compare against the oracles named, and were seen to
  fail.
- The report's axiom list for each fixture matches Lean's output exactly,
  as a set.

**Deviations.**

- D20's "tier 1 skipped" is built as skipping the exact pass. The `Float`
  pass needs no exact reading, so it still runs, and a claim on a query
  with `sqrt()` that does not look at values (one row per key) is proven
  with no axiom. Besides `sqrt`, `exp`, `log` and `^`, a `NaN` or infinite
  constant has no exact reading, and `^` on `int32` is refused too
  (design §5.2, §5.5).
- `cast(x, string)` of a `float64` stays refused. `zutable` writes a
  double's shortest round-trip digits, which the model does not compute
  yet (design §5.1).
- `sum()` and `mean()` on `float64` add in row order, but R adds in
  `long double` where it has one. They agree within the goldens'
  tolerance unless partial sums cancel values of very different sizes,
  so the aggregate goldens draw from moderate values. R's `^` takes
  `powl()` there too, one unit in the last place from `pow()` at
  `0.15 ^ 3`, within the same tolerance (design §5.1, §7).
- The lemma that splits an `Option` a definition binds is stated for
  `Rat` only. Stated for every `Option`, `grind` case-split `Float`
  values in the `Float` pass for minutes. `check()` puts no time limit
  on a proof:
  [#22](https://github.com/pedrobtz/zuproof/issues/22), since fixed by
  `check(timeout = )` (design D26).
- DuckDB's `cast(x, int32)` of a `float64` rounds a fraction and accepts
  `-2^31`: filed as
  [zutable#127](https://github.com/pedrobtz/zutable/issues/127) and listed
  in `helper-golden-known.R`.
- An extra test: assumptions and NOT NULL columns are hypotheses of the
  exact reading, in `tests/testthat/test-axioms.R`.

**Design.** [§5.5](design.md#55-three-tiers-of-checking),
[§5.7](design.md#57-the-report-and-its-axioms),
[§6](design.md#6-where-the-guarantee-can-fail),
[D8, D13, D16 and D20](design.md#11-decisions).

## Stage 5b — User translations for r()

**Issue.** [#20](https://github.com/pedrobtz/zuproof/issues/20), sub-issue
of [v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `quick`.

**Goal.** `r()` nodes work at all three levels of design §5.6, with the
Lean definitions `lean_as()` names read from the user's directory and
checked against the R function by a differential test. After Stage 5a,
and before Stage 7, which reuses the directory.

**Work.**

- `check(..., lean = NULL)`: a directory of the user's Lean modules,
  added to the generated Lake project as a `lean_lib` whose `srcDir` is
  that directory; build output stays in the cache project, and nothing
  is written to the user's directory (D17).
- Level 1: an `r()` node as an `axiom` of its declared type, a function
  of the whole column, or of the group's column inside an aggregate
  (D18).
- Tier 2 for a query with a level-1 node, in R: tables from the same
  seeded generator, the query run through `zutable`, each result judged
  with `claim_eval()`; status `tested`, noted "tested in zutable; r() not
  modelled" (D19).
- Level 2: `lean_as(f, name, type)`, name only; an `axiom` that the R
  function is the Lean definition; the differential test of D21, and
  `zuproof_translation_error` with the first differing input and both
  outputs. A `float64` signature's definition generic over the number
  type, so `Float` and the `Rat` reading share it.
- Level 3: a body that uses only vocabulary functions translated like a
  plan expression.
- The `lean_as()` row of `.agents/assurance.md` filled.

**Tests.**

- `lean_as()` on an R function that differs from its Lean definition on
  one edge input (`-0`, or `NA` against `NaN`): `check()` stops with
  `zuproof_translation_error` carrying that input and both outputs
  (equivalent inputs compared), in `tests/testthat/test-lean-as.R`.
- A function that is not row-wise but agrees with a row-wise Lean
  definition on the inputs in order: the reversed-vector call catches it,
  in `tests/testthat/test-lean-as.R`.
- A matching `lean_as()`: the claim is proven and the report lists its
  axiom, tested on 10000 inputs, in `tests/testthat/test-lean-as.R`.
- A level-1 node: a key claim is proven and the report names the node's
  axiom, in `tests/testthat/test-lean-as.R`.
- A level-1 node read per column: a claim that holds row-wise but not on
  the column (`r(seq_along(v), int32)` equal for equal `v`) is not
  proven, and tier 2 in R finds it `false` with a counterexample that
  `zutable` replays (round trip), in `tests/testthat/test-lean-as.R`.
- A level-1 node, true claim: tier 2 in R reports `tested` with its
  note, never `proven`, in `tests/testthat/test-lean-as.R`.
- `check(lean = )` leaves the user's directory byte-identical, and works
  with a space and `é` in its path, in `tests/testthat/test-lean-as.R`.
- A level 3 body translates like a plan expression (snapshot), in
  `tests/testthat/test-translate.R`.

**Exit criteria.**

- The tests exist, compare against the oracles named, and were seen to
  fail.
- The differential test fails when the Lean definition is altered on one
  input.

**Deviations.**

- Level 3 is tested by the differential test too, which design §5.6 does
  not ask for: R's own functions are not `zutable`'s vocabulary (`NaN >
  0` is `NA` in R and `TRUE` in `zutable`; an `int32` overflow is `NA` in
  R and an error in `zutable`). So §5.6's example body, on a `float64`
  column, stops `check()` at `NaN`; it goes through `lean_as()` instead.
  Pending the maintainer's approval (design §5.6, Built 2026-12-11).
- A level-1 node is refused where no column holds it: a `by` key and a
  group-level expression outside an aggregate's argument (`having`). D18
  reads a node as a function of the step's or the group's columns, and
  those positions have neither (design §5.6).
- A query with a `lean_as()` node and no `lean =` is refused before
  Lean runs, rather than failing in Lean's build.
- The automatic script needed two model lemmas for a translated `abs()`:
  `F64.abs`, `floor` and `ceil` on `Rat` unapplied, and a `grind`
  pattern taking `some (decide p) ≠ some true` to `¬p`.
- Extra tests: the bit-for-bit comparison (`NaN` payloads, `NA` against
  `NaN`, `-0`), the values in the error message under a hostile locale
  and options, the differential's inputs (every D21 edge, the grid
  crossed, 10000 rows), an R function that fails and a definition Lean
  cannot evaluate, `lean_as()` and `check(lean = )` refusals, the
  lakefile, level resolution, level-1 nodes compiled and run against
  `zutable` (whole column, per group, recycled, with a check), and the
  refusal of `r()` in claims, in `tests/testthat/test-lean-as.R`,
  `test-translate.R` and `test-claims.R`; the inputs' count around the
  grid's size and 10000, in `lean/Test/Differential.lean`.

**Design.** [§5.5](design.md#55-three-tiers-of-checking),
[§5.6](design.md#56-user-translations-for-r-nodes),
[§5.7](design.md#57-the-report-and-its-axioms),
[D7 and D17 to D21](design.md#11-decisions).

## Stage 6 — Joins, distinct, sort, limit, and same()

**Issue.** [#8](https://github.com/pedrobtz/zuproof/issues/8), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `quick`.

**Goal.** The model covers the rest of the v0.1.0 plan steps, and two
queries can be proven to give the same rows or the same total.

**Work.**

- `join` (equi-joins), `distinct`, `sort` (stable, `NA` last) and `limit`
  in the model and the translator, with goldens.
- `same()` and `same_total()`.

**Tests.**

- Each new step: the model vs both executors on goldens with ties,
  duplicates and `NA`, in `tests/testthat/test-golden-steps.R`.
- `same()` proves an equivalent rewrite, and for a non-equivalent one the
  counterexample, run through `zutable`, gives different rows for the two
  queries, in `tests/testthat/test-same.R`.

**Exit criteria.**

- The tests exist, compare against the oracles named, and were seen to fail.

**Deviations.**

- `same()` and `same_total()` record a claim about the first query, with
  a description made from the call, which `check()` of that query checks;
  the vignette had them as calls that stand alone (design §5.4, Built
  2026-12-11).
- An `r()` node in either query of `same()` or `same_total()` is refused
  (`zuproof_unsupported_error`, kind `same`): comparing two queries'
  axioms needs D19's tier 2 in R for both (design §5.4).
- The DuckDB helper now reads `zt_plan()`'s nodes, not the plan record,
  which a join does not keep (design §7); the core, vocab and float64
  goldens go through it too.
- The automatic script needed model lemmas for the new steps (a sort keeps
  its rows, a row of a limit, `distinct`, `sortZip` or join comes from its
  inputs, `distinct`'s keys are unique), `grind` facts for `&`, `!`,
  `isNone` and matching keys, and `List.filter_map` in its simp set
  (design §5.1).
- Extra tests: the translations of the new steps run in Lean on every
  steps golden against `zutable` (`test-translate-lean.R`); snapshots of
  their Lean source, a sort key from a dropped column, `limit` past
  `int32` under hostile options, and the refusals of malformed plans and
  of `r()` in a sort key (`test-translate.R`); claims after each new step
  proven, and a false claim after a join replayed on both tables
  (`test-claims.R`); `same()`'s recording, refusals, statement and
  `identical()` semantics for `NA`, `NaN` and `-0`, and two joins
  compared (`test-same.R`).

**Design.** [§3](design.md#3-scope),
[§5.1](design.md#51-the-lean-model-of-zutable),
[§5.4](design.md#54-claims) and [§1.3](design.md#13-motivating-uses).

## Stage 7 — Risk example end to end

**Issue.** [#9](https://github.com/pedrobtz/zuproof/issues/9), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `quick`.

**Goal.** The design's motivating risk aggregation goes through all three
tiers, with one claim proven by hand in `lean/Proofs/`, and the Get started
vignette runs what it can without a toolchain.

**Work.**

- The risk example as a test fixture; a hand proof in
  `Proofs/loss_by_desk.lean`, under the directory `check(lean = )` reads
  (D17, Stage 5b).
- Statements regenerated without touching proofs; a proof whose statement
  changed is reported as broken.
- The Get started vignette: `eval` on for chunks that need no toolchain.

**Tests.**

- The hand proof checks, and after a change to the query the report says
  "broken", in `tests/testthat/test-proofs.R`.
- Regeneration leaves `lean/Proofs/` byte-identical, in
  `tests/testthat/test-proofs.R`.

**Exit criteria.**

- The tests exist and were seen to fail.
- The vignette builds in `R CMD check`.

**Deviations.**

- The stage stopped before any code: design §5.5 named `Proofs/` but not
  how a proof reaches its statement (the query's modules are under an
  MD5 directory), which theorem proves which claim, or what "broken" is.
  The maintainer decided D27 (2026-12-11): `check()` writes the alias
  `Checks/<query>.lean` for a query whose name is a plain identifier;
  the statement is `Claim.«description»` and the proof `theorem
  Proof.«description»`; broken means the proof no longer proves the
  statement as generated now, so a proof the change leaves valid stays
  proven. `broken` is a fifth status, and the hand proof is tried before
  the automatic script (design §5.5, §11).
- A description Lean cannot spell in guillemets (one holding `«`, `»` or
  a control character) is refused by `claim()`, `same()` and
  `same_total()` with `zuproof_claim_error`, rather than escaped: an
  escaped name is not one a person can type into a proof (D27).
- A `lean` directory holding only `Proofs/` is accepted; it was refused
  for having no module, and its modules are the lib `UserProofs`, which
  the `User` lib leaves out.
- Where `Proofs/<query>.lean` does not build, Lean cannot say which
  claims it proves; a claim the file names (comments left out) is broken,
  the others are tried as if it had none.
- The vignette's `check()` chunks stay `eval = FALSE`, with the output
  `check()` printed, since the vignette builds without Lean (D9); every
  other chunk runs.
- Extra tests: the probe that tells a proof of the current statement from
  one of another, in `lean/Test/Hand.lean`; `check()`'s order of Lake
  runs and the report for each outcome, with a scripted `lake`
  (including a hand proof stopped at the time limit); a hand proof of the
  statement before an `assume()` (type changed, file builds) and one that
  survives a change of formula; a hand proof on the exact `float64`
  reading and one with `sorry`, whose `sorryAx` the report lists; a
  change that makes the claim false, reported `false` with the
  counterexample replayed through `zutable`; the description refusals
  and the alias file, in `tests/testthat/test-proofs.R`.

**Design.** [§1](design.md#1-what-zuproof-is),
[§5.5](design.md#55-three-tiers-of-checking) and
[D27](design.md#11-decisions).

## Stage 8 — Assurance

**Issue.** [#10](https://github.com/pedrobtz/zuproof/issues/10), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `quick`.

**Goal.** `.agents/assurance.md` is complete for the kinds `spec` and
`emits`.

**Work.**

- Every Boundaries and Limits row filled, or its gap filed.
- The coverage report read; untested branches that hide a missing oracle
  filed as issues.

**Tests.**

- None new; the stage reads what earlier stages wired.

**Exit criteria.**

- `assurance.yml` green, and every remaining `gap #<issue>` either closed
  or moved under "After 0.1.0" with a reason.

**Deviations.**

- Tests were added after all: the audit found rows and branches whose
  oracle existed but which no test reached, and filling them was smaller
  than filing them. The `int32` limit is straddled on `date - date` and
  `round(x, -1)` too (the row named `+`, `-` and `*` only); a `having`
  with a check of its own, and a level-1 `r()` node with a check in an
  aggregate's argument, run in Lean against `zutable`; tier 2 in R under
  assumptions; the differential test's edges (Lean giving no value, an R
  error on the inputs reversed, the first 100 inputs searched for the one
  an R error is reported on, a new Limits row); a primitive under
  `lean_as()`; the table reader's refusals; `assume()` on two tables.
  Each was seen to fail with the code it guards broken.
- The PDF manual (zuproof#29): `lean_as()`'s type variable `φ` became `phi`,
  and `tests/testthat/test-manual.R` holds the Rd sources to Latin-1,
  since `devtools::check()` builds no manual.
- Coverage is read with the Lean tests run in place
  (`covr::package_coverage(type = "none", code = testthat::test_dir(<the
  source's tests/testthat>))`): from the installed copy the Lean tests
  skip, since they need `lean/` at the package root. 95.5% with them;
  what is left unrun is refusals of plans `zutable` does not make, Lean
  failures reported as `zuproof_lean_error`, and the Windows branches.
- No gap was left open, so none moved to After 0.1.0.

**Design.** [§7](design.md#7-validating-the-model-against-zutable) and
[§9](design.md#9-testing).

## Stage 9 — Full CI

**Issue.** [#11](https://github.com/pedrobtz/zuproof/issues/11), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `full`.

**Goal.** The full r-actions profile is green on the default branch's code.

**Work.**

- Run the full profile (`full-ci` label) and fix everything it finds:
  every platform leg, `nosuggests`, `nold`, cran-special, the platform
  legs that install Lean.

**Tests.**

- Whatever each fix needs, test first.

**Exit criteria.**

- A full-profile run green on the pull request, and a dispatched one green
  on the merge commit.

**Deviations.**

- The full profile found nothing to fix. Dispatched on `main` at
  `a82db71` (Stage 8's merge), every leg passed first time:
  [R-CMD-check](https://github.com/pedrobtz/zuproof/actions/runs/48789958352)
  (`Status: OK` on macOS, Windows release and devel, Ubuntu release and
  oldrel-1, `nosuggests`, `nold`, `clang23`, `ubuntu-clang`,
  `ubuntu-gcc16`),
  [platforms](https://github.com/pedrobtz/zuproof/actions/runs/48789963589)
  (`install_elan()` and the Lean tests from R on macOS and Windows, no
  failures; the skips are the tests that run on the other OS only),
  [lean](https://github.com/pedrobtz/zuproof/actions/runs/48789969536),
  [coverage](https://github.com/pedrobtz/zuproof/actions/runs/48789975038)
  and [assurance](https://github.com/pedrobtz/zuproof/actions/runs/48789979862).
  No test was added, since no fix was needed.
- The pull request changes only this file and `CLAUDE.md`, so r-actions'
  docs-only gate skips its checks even under `full-ci` (the label raises
  the profile, not the file rules). The full run on the pull request's
  code is therefore the dispatched one above, on the same tree less these
  two files; the dispatched run on the merge commit stands as the exit
  criterion's second half.

**Design.** [§9](design.md#9-testing).

## Stage 10 — v0.1.0 readiness

**Issue.** [#12](https://github.com/pedrobtz/zuproof/issues/12), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `full`.

**Goal.** The package is ready to release.

**Work.**

- `Version: 0.1.0` and the matching `NEWS.md` heading.
- `cran-comments.md` listing the r-actions CI legs as test environments.
- `urlchecker::url_check()` and `spelling::spell_check_package()` clean.
- `Remotes:` removed if `zutable` is on CRAN by then; otherwise kept, and
  the release goes to r-universe only.
- `ZuProof` pinned at a tag the R package names (§5.8).

**Tests.**

- None new.

**Exit criteria.**

- A full-profile r-actions run green on the merge commit.

**Deviations.**

- `zutable` is not on CRAN (2026-12-11), so `Remotes: pedrobtz/zutable`
  stays and 0.1.0 goes to r-universe only; CRAN waits for `zutable`.
- `ZuProof` is pinned by commit, not by tag
  ([D28](design.md#11-decisions)): the portfolio's rules forbid a stage to
  tag. `zuproof_lean_rev` in `R/check.R` is `9c008a9` (Stage 9's merge,
  whose `lean/` this stage does not change). Two tests were added, in
  `test-toolchain.R`: the pinned commit's `lean/` is the checkout's
  (`git diff`, run in `lean.yaml`, which now clones the whole history;
  seen failing with a commit whose `lean/Golden/Vocab.lean` differs, and
  with a commit that does not exist), and `check()`'s lakefile resolves
  to the pinned commit from GitHub (`lake update`, a Lean test needing the
  network; seen failing with a commit that does not exist).
- [#27](https://github.com/pedrobtz/zuproof/issues/27) (`same()` of a
  filter moved across a join is never proven) is deferred to
  [After 0.1.0](#after-010): such a claim is tested, never wrongly
  proven or refuted.

**Design.** [§5.8](design.md#58-running-lean-from-r) and
[D6](design.md#11-decisions).

## Stage 11 — Review

**Issue.** [#13](https://github.com/pedrobtz/zuproof/issues/13), sub-issue of
[v0.1.0](https://github.com/pedrobtz/zuproof/issues/1).

**CI.** `full`.

**Goal.** The release candidate is reviewed twice, and the findings fixed.

**Work.**

1. Critical review (`pkg-critical-review`): code, tests and style. Its
   blocking and required findings become sub-issues of this stage's issue,
   fixed together in one pull request.
2. CRAN review (`pkg-cran-review`), after those fixes, every FAIL and WARN
   resolved.

**Tests.**

- Each fix comes with the test that was seen to fail.

**Exit criteria.**

- Every blocking and required review issue closed, the `pkg-cran-review`
  table clean, `NEWS.md` reflecting any user-visible fix, and a
  full-profile run green on the default branch, whose head becomes the
  release commit.

**Design.** All of design.md.

**Deviation (2026-12-11).** The critical review's findings are fixed in
several pull requests, not one: their fixes are large and independent
(the model and claims, the axiom reading and hand-proof modules, the
rest), and each needed its own maintainer decision first. The model and
claims pull request closes zuproof#35, zuproof#42, zuproof#58, zuproof#60 and zuproof#61 and records D29 to
D33. The user's Lean as untrusted input (the axiom reading and
hand-proof modules) closes zuproof#37, zuproof#38 and zuproof#59 and records D34 to D37.

**Deviation (2026-12-23).** The last of them, zuproof#74, waited for `zutable`
0.1.0, which gave dates a finite range (zutable#128). It closes zuproof#36
(D38), drops the known disagreements that release fixed, and carries the
CRAN review's fixes. As the stage's own pull request it closes zuproof#13 too,
and the full run on `main` after its merge is the stage's last check.

## After 0.1.0

- [§3](design.md#3-scope): updates (`:=`), windows, lazy sources beyond
  their plan, and `float64` proofs other than under D8: out of the v0.1.0
  scope by design.
- [D8](design.md#11-decisions): `float64` functions that need real analysis
  (`sqrt`, `exp`, `log`, `^`), through the opt-in Mathlib package (D13).
- [D22](design.md#11-decisions): the `@lean` roxygen tag for a package's
  `lean_as()` translations. Installed packages keep no roxygen comments,
  and a `lean_as()` call does the job.
- [§8 L1 to L3](design.md#8-requests-to-zutable): list aggregate, `unnest`,
  ordered windows in `zutable`; not needed by v0.1.0.
- [§12](design.md#12-open-questions) Q2 (`zusmt` as a second checker), Q3
  (Lean names in `zt_vocab`), Q4 (runtime checks for `assume()`) and Q7
  (lineage proofs).
- [#27](https://github.com/pedrobtz/zuproof/issues/27): `same()` of a
  filter moved across a join is tested, never proven; the model lacks the
  lemmas that a filter on one input's columns commutes with the join. A
  gap in what the automatic script proves, not a wrong result, so it does
  not hold up 0.1.0.

## Blocking open questions

None. Q1, Q5, Q6 and Q8 were decided on 2026-12-10 as
[D12 to D15](design.md#11-decisions), and what Stage 5 left open on
2026-12-11 as [D16 to D24](design.md#11-decisions). Stage 3 waited on a
dependency rather than a question, request
[L0](design.md#8-requests-to-zutable), merged in `zutable` on 2026-12-10.
