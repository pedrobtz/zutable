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
tier 1 on both, and the axioms of each proof in the report (from
Stage 11, D35, as Lean's kernel collects them). Stage 5b translates
`r()` nodes at the three levels of design §5.6 (D17 to D19, D21): an axiom of whole columns, tested in `zutable`;
`lean_as()` with `check(lean = )`, the user's Lean directory; a
vocabulary body; each translation tested on 10000 inputs before any
proof. Stage 6 adds `distinct`, `sort`, `limit` and `join()` to the model
and the translator, checked against both executors on the steps goldens,
and exports `same()` and `same_total()` (design §5.4). Stage 7 runs the
design's risk example through all three tiers: a claim proven by hand in
`Proofs/<query>.lean` of `check(lean = )`'s directory, checked against
the statement as generated now and reported `broken` when it no longer
proves it (D27); the Get started vignette runs every chunk that needs no
toolchain. Stage 8 completes `.agents/assurance.md`. Stage 9 ran the
full r-actions profile, every R CMD check leg and the macOS and Windows
Lean legs, green with nothing to fix. Stage 10 readied v0.1.0: version,
`NEWS.md`, `cran-comments.md`, `inst/WORDLIST`, and `ZuProof` pinned by
commit (D28). Stage 11, the review, fixes its findings in several pull
requests; the model and claims one decided D29 to D33: `sum()` and
`mean()` opaque on `Float` and tested in `zutable`, one axiom per `r()`
call (per group key in an aggregate), tier 2 after an exact proof, bare
names as columns and `..x` read at `claim()`, and `upper()`/`lower()`
beyond ASCII opaque. The last review pull request (D38, #36) gives
`date` `zutable`'s range, ±(2^31 − 2) days, with `Zt.dateFail` on date
arithmetic and `date_trunc()`, and drops the known disagreements
`zutable` 0.1.0 fixed. The roadmap in `.agents/roadmap.md` takes it to
v0.1.0.

## Versions and dependents

The current version's parent issue is
[#1](https://github.com/pedrobtz/zuproof/issues/1) for `v0.1.0`. Sibling
packages that depend on this one: none. It depends on `zutable` 0.1.0,
which is on r-universe but not CRAN (`Remotes:`), so v0.1.0 goes to
r-universe only, keeping `Remotes:`; CRAN waits for `zutable`. Its plan
accessor,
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
  (`lean_filter()`, `lean_project()`, `lean_aggregate_step()`, and from
  Stage 6 `lean_distinct()`, `lean_sort()`, `lean_limit()`,
  `lean_join()`), and translates expressions in `lean_expr()` (column, literal, call; calls in
  `lean_call()` and `lean_aggregate_call()`). Each reading of `float64`
  (`lean_reading()`, "float" or "exact", Stage 5a) is one fold: a plan
  whose steps compute or carry a `float64` gets the exact one too, in
  `namespace Exact` (`noncomputable section`), with `exactRow<n>` mapping
  an input row through `ZuProof.float64_exact`, or a `-- No exact
  reading` comment and `exact_refusal` (kind `exact`). A `float64` key
  groups on `Float` by `Zt.key64`, its column the group's first value. It
  returns the namespace's lines, the vocabulary entries the plan calls,
  its input and result row structures, and `exact`. With `shared`
  (Stage 6) it translates the second query of `same()` in a namespace
  nested in the first's, on the first's input rows, matched by name.
- `R/lean-text.R`: how values and names are spelled in Lean, from bits and
  code points (`lean_value()`, `lean_string()`, `lean_ident()`,
  `lean_fields()`, `lean_cell()`, `lean_rat()` a double as an exact
  rational from its bits), and `lean_tokens`, the identifier-like
  tokens of Lean v4.36.0 (a Lean test checks the list).
- `R/errors.R`: `zuproof_abort()`, conditions of class
  `zuproof_<kind>_error` and `zuproof_error`: `type`, `plan`,
  `unsupported`, and from Stage 4 `claim`, `toolchain`, `lean` (Lean
  failed, or printed what zuproof cannot read; fields `output`, `status`)
  and `install` (field `reason`), and from Stage 5b `translation` (the
  differential test failed; fields `fn`, `definition`, `reason`, `input`,
  the outputs).

`r()` nodes (design §5.6), Stage 5b:

- `R/rnode.R`: `r_resolve()` reads a node at level 2 (`lean_as()`'s
  function, by name in the query's environment), 3 (a closure whose body
  `zutable` plans as one vocabulary expression, `r_body_typed()`) or 1;
  `lean_r()` is the translator's case: level 1 an `axiom <ns>.r<k>` of
  whole columns, one per call (D30: `r_number()` marks each call's plan
  position, `zuproof_at`, the key of its axiom), taking the group's key
  `k` first inside an aggregate (`having` binds `k` from its result row),
  bound per step by `let rc<n>` (`lean_scope()`,
  `lean_r_lets()`) and read with `ZuProof.rCell` in the `Idx` steps;
  level 2 `opaque R.<f>` and `axiom R.<f>_eq`; level 3 the body in place.
  `lean_translate(plan, name, env = )` records the nodes in `rnodes`,
  `opaque` when one is level 1, and `unmodelled`: `"r"` for a level-1
  node, `"sum"` for a `sum()` or `mean()` of numbers
  (`vocab_float_opaque`, D29), either making tier 2 run in R.
- `R/lean-as.R`: `lean_as()`, exported, records into `lean_as_registry`
  by the function's name; `lean_as_inputs` (10000).
- `R/differential.R`: the differential test (D21): `diff_lean_text()`
  writes `Diff.lean`, `diff_read()` reads Lean's tables, `diff_check()`
  runs the R function through `zutable`'s `r()` (`diff_run_r()`), in
  order and reversed, compares with `diff_same()` and raises the
  translation error.

Claims and checking (design §5.4 to §5.8), Stage 4:

- `R/claims.R`: `claim()` and `assume()` record into `claims_registry` by
  the name the query is passed by; from Stage 6 so do `same()` and
  `same_total()` (`claim_pair()`, forms `same` and `same_total`,
  `claim_total()` the query of a total), whose statement `pair_lean()`
  writes (rows as `ZuProof.Key` lists, and from D25 the `ok` conjunct
  `(run ...).isOk = true → (Other<k>.run ...).isOk = true` when the
  second query's `run` has checks, `lean_translate()`'s `checks`), and
  `same_rows()` decides in R. `claim_typed()` has `zutable` type a
  claim's arguments, as the last `project` of `q(...)[, .(...)]`;
  `claims_lean()` writes the statements (D15: `p r = some true`, keys as
  `Nodup` of an `Option` tuple, NOT NULL columns and assumptions as
  hypotheses; on `Float` a `float64` key through `Zt.key64`, and each form
  again on the exact reading, or the refusal); `claim_eval()` is D15's
  `isTRUE()` in R. From D32: a bare name must be a column
  (`claim_check_symbols()`, in `claim_typed()`), and `claim_new()` reads
  each `..x` (`claim_dot_names()`) once, keeping it in `values`, which
  `claim_values_text()` prints.
- `R/check.R`: `check()` writes the project
  (`R_user_dir("zuproof", "cache")/project`, a query's modules under
  `Checks/Q<md5 of its name>/`: `Query`, `Claims`, `ProofN`, `ExactN`,
  `TestN`), runs `lake build` per proof (`ProofN` on `Float`, then
  `ExactN` on the exact reading), `lake lean` per test, reads the
  `#zuproof` lines `ZuProof.Sample.report` prints, replays a
  counterexample through `zutable` (`check_replay()`), and returns a
  `zuproof_report` (statuses `proven`, `tested`, `false`, `unknown`; per
  proven claim its `reading` and `axioms`, per claim with no exact reading
  `refused`). From Stage 5b: `check(lean = )` (`user_lean()`, the
  `User` library in `lean_lakefile()`), `Diff.lean` before any proof, and
  for a query with a level-1 node `Sample.lean` and tier 2 in R
  (`check_tier2_r()`, `check_shrink_r()`, the claim's `note`) instead of
  `TestN`; the report's `translations` and `glosses`. From Stage 6:
  `check_sides()` translates the second query of each `same()` claim as
  `Other<k>` in `Query.lean`, and `check_replay_pair()` runs both queries
  on a counterexample. From D25: a pair's `ProofN` proves `claimN_ok` on
  `run` and `claimN_rows` on `query` (`check_pair_proof()`), its test
  counts `q2` raising where `q1` does not as false, and the replay names
  the query that raised (`raised`); `zt_try()` reads
  `zutable_value_error` and `zutable_multiple_error` as no result. From
  D26: `check(timeout = 120)` (`check_timeout()`), `lake build ZuProof
  zuproof_kernel` first with no limit, then every run under the limit: a
  stopped proof or test is recorded in the claim's `stopped`, a stopped `Claims` or
  `Diff` build raises `zuproof_lean_error` (field `timeout`).
  From Stage 7 (D27): `Claims` declares `Claim.«description»` (and
  `.exact`) per claim, `Checks/<query>.lean` imports it, and a hand proof
  in `Proofs/<query>.lean` (the lib `UserProofs`) is tried first;
  otherwise the claim is `broken`, tested by tier 2 and `false` when that
  finds a counterexample. The report's `proofs` and per claim `hand` and
  `tier2`. From Stage 11 (D34 to D37, #37, #38, #59), in phases: build
  `Proofs.<query>`, then `kernel()` (zuproof_kernel, requests in
  `Hands.txt`) says per claim what the hand proof proves and which user
  modules the file imports; tier 1 builds `ProofN`/`ExactN` for the
  others and `LiftN` for a hand proof on the exact reading; one more
  `kernel()` run (`Axioms.txt`) collects the axioms of each built
  theorem and lifts; a proof counts only on `kernel_allowed()`'s axioms
  (else hand `reason` `"axioms"`, or the claim's `unaccepted`); then
  `replay()` (`lake env leanchecker`) on the user modules a would-be
  proof rests on (else hand `reason` `"kernel"`; a `lean_as()` module
  refused stops `check()`); then per claim tier 2. `Query.lean` and
  `Diff.lean` import the user's modules only with a `lean_as()` node.
  From Stage 11: tier 2 in R for every claim `check_unmodelled()` names
  (a level-1 node, or D29's `sum()` and `mean()`; a pair through
  `check_tier2_pair_r()`), noted by
  `check_r_note()`; and tier 2 after a proof on the exact reading (D31),
  `false` with `check_exact_note` when `zutable` confirms its
  counterexample, else `proven` with its `tier2`.
- `R/proofs.R` (Stage 7, D27): `hand_name()` (a description's Lean name,
  or `zuproof_claim_error`), `hand_plain()`, `hand_alias_write()`,
  `hand_file()`, `hand_statements()`, `hand_mentions()` (which claims a
  file that does not build names), and the report's `hand_why()` and
  `hand_error_lines()`.
- `R/kernel.R` (Stage 11, D35 to D37): what zuproof_kernel is asked and
  answers: `kernel_hex()`, `kernel_unhex()`, `kernel_name()` (a name's
  components as the executable reads them), `kernel_key()` (as it writes
  them), `kernel_requests()`, `kernel_read()` (its `#zuproof` lines,
  strictly, else `zuproof_lean_error`), `kernel_allowed()` (the axioms a
  proof may rest on, by key) and `kernel_unaccepted()`.
- `R/axioms.R`: how the report lists a proof's axioms
  (`axioms_beyond_lean()`, `axioms_describe()`, the gloss of
  `ZuProof.float64_exact`).
- `R/rsource.R`: reads the tables Lean prints as R source, accepting only
  what `ZuProof.RSource` writes.
- `R/toolchain.R`: the lookup (`lean_toolchain()`), `lake_run()` (working
  directory the project, `ELAN_HOME` and `LAKE_CACHE_DIR` set and restored
  by `local_envvars()`; a wall-clock `timeout` through `system2()`, its
  result's `timed_out`, D26; output through a file, since on Windows R
  leaves a piped command's children running at the limit), and
  `install_elan()` with the pinned elan
  release and its SHA-256s.

`lean/` is the Lake project `zuproof` (D6, D12), pinned to Lean and
Plausible `v4.36.0` (D13):

- `ZuProof/` the model: `Float64` (D16: `axiom float64_exact`, the class
  `F64` of the two readings of `float64`, `Float` and `Rat`, with
  `zutable`'s `NaN` rules, R's rounding and `Float64.key`), `Types` (`Ty`,
  the `int32` range, `Date`,
  `Failure`), `Row` (`Cell`, `Column`, the class `Row`), `Table` (`Table`,
  `filter`, `project`, `aggregate`, `aggregateAll`, `aggregateHaving`,
  `aggregateAllHaving`, `groups`, `guard`, `firstFail`; Stage 6:
  `distinct`, `sort`, `sortZip`, `limit`, `limitAll`, the joins with
  `Multiple` and `guardMultiple`, and `Key`, a value as `identical()`
  compares it), `Order` (`SortKey`, `keyCmp`, `lex`), `RNode` (a
  level-1 `r()` node's column by position: `rCell`, `filterIdx`,
  `projectIdx`, `guardIdx`), `Zt` (the
  vocabulary: `Zt/Arith`, `Compare`,
  `String`, `Date`, `Aggregate`, `Cast`, `Float64`, the last generic over
  the reading),
  `Lemmas` (proven once, in the `zuproof` simp set; D25's `isOk` of a
  `run` reduced to its checks, `toBool_guard`, `toBool_guardMultiple`),
  `Tactic`
  (`zuproof_auto [q]`, the automatic script), `RSource` (tables printed as
  R source, for goldens and counterexamples), `Sample` (Plausible's random
  tables and the `#zuproof` lines `check()` reads; `Sample.tables`, the
  tables tier 2 in R runs), `Differential` (the differential test's
  inputs, D21's edge grid then random bits, and `run`, which prints them
  with a definition's outputs), `Kernel` (Stage 11, D35: the
  `zuproof_kernel` executable's code, not imported by `ZuProof`; root
  `ZuProofKernel.lean`). `ZuProof` imports Plausible.
- `Golden/` test code: `Write` (golden files as R source, re-exporting
  `ZuProof.RSource`; `TPlan`, a translated plan of one or two named
  inputs as the generator runs it), `Core`, `Vocab`, `Float64` and
  `Steps` (the input tables of the Stage 1, 2, 5a and 6 plans; `Steps`
  pairs `x` and `y` for joins), `Gen/*` (the plans, generated by
  `tools/golden-plans.R`: never edit them).
- `GenGolden.lean` the `gen_golden` executable; `Test/` the Lean tests,
  which pass when they build (`Test/Float`: the kernel computes IEEE
  rounding, so a law axiom on `float64_exact` would prove `False`, D16;
  `Test/Differential`: the differential inputs' count and order, and
  `rCell`; `Test/Kernel`: zuproof_kernel's answers; `Test/Aggregate`:
  `sum()` and `mean()` opaque on `Float`, D29; `Test/String`:
  `upper()` and `lower()` beyond ASCII opaque, D33).

## Invariants that are easy to break

- `lean/` is excluded from the R tarball (D6): add `^lean$` to `.Rbuildignore`
  when the directory is created, or `R CMD check` ships a Lake project.
- The package must install, and `lean_source()` must work, without `elan` or
  `lake` on the `PATH` (D9). Tests needing Lean skip without a toolchain.
- The report never shows a tested claim as proven, and its axiom list comes
  from Lean's kernel (zuproof_kernel's `Lean.collectAxioms`), not from
  `zuproof`'s own bookkeeping (§5.5, §5.7). Nothing `check()` reads comes
  from a message a Lean file prints (D35): the user's Lean is untrusted
  input (D34 to D37), and no generated module imports it without a
  `lean_as()` node.
- `check(lean = )` writes nothing in the user's directory (D17): Lake's
  output goes to the cache project. No proof runs before the
  differential test of every translated `r()` node passed (D21), and a
  query with a level-1 node is never tested in Lean, whose axioms
  cannot run (D19). `Proofs/` is the user's too: `check()` regenerates
  the statements and never touches the proofs, and a hand proof is
  proven only when Lean's kernel checks it against the current
  statement, rests on no axiom beyond `kernel_allowed()`'s, and the
  kernel replays the user's modules it rests on (D27, D35 to D37).
- Nothing installs from `check()`, tests or examples (D14). Tests that
  look for a toolchain isolate `HOME`, `ELAN_HOME` and `PATH`
  (`local_no_toolchain()`), never this machine's `~/.elan`.
- `zuproof_lean_rev` (`R/check.R`), the commit whose `ZuProof` a
  release's `check()` fetches, has the same `lean/` as the checkout (D28;
  `test-toolchain.R` checks it with `git diff` in `lean.yaml`). A pull
  request that changes `lean/` commits that change first, then moves the
  pin to that commit in a later commit; merged with a merge commit, never
  squashed or rebased.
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
`zutable`'s `?vocabulary` page and the goldens). `test-helper-duckdb.R` checks, in a child R that cannot load `duckdb`
or `DBI`, that `skip_if_no_duckdb()` skips, and that every test reaching
DuckDB calls it first: the `nosuggests` leg runs no tests (#47).
`helper-duckdb.R` reaches
`zutable`'s internal `zt_sql_expr()` with `getFromNamespace()`, by the
maintainer's choice (design §7), and only there. `helper-golden-known.R`
lists the disagreements filed in `zutable`: the comparisons leave them out,
and each has a test that skips naming its issue and fails once it is fixed,
so remove the entry with the fix. It is empty since `zutable` 0.1.0;
`test-helper-golden-known.R` tests the mechanism on fixture entries
(`local_golden_known()`). `helper-vocab.R` reads the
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
(Lean: design §1's claim proven under `float64_exact`
alone, a `float64` key proven on `Float` with no axiom, assumptions as
hypotheses of the exact reading) and, in
`test-claims.R`, the `sqrt()` refusal and the wider random pool. A
golden run muffles base R's own warnings (`golden_run()`): zutable raises
none, and R's `^` warns on `(-Inf)^1e300` while giving the model's value.

Stage 5b adds `test-lean-as.R` (`lean_as()` and `check(lean = )`
refusals, level resolution, the bit-for-bit comparison, the lakefile;
Lean: the differential test stopping `check()` on `-0`, `NA` against
`NaN` and a function that is not row-wise, a matching translation proven
with its axiom against `Lean.collectAxioms`, level-1 nodes proven, found
false and tested by tier 2 in R, level-1 axioms given the R code's
meaning and run against `zutable`, the differential's inputs, the user's
directory byte-identical) and, in `test-translate.R` and
`test-claims.R`, the level-1 and level-3 snapshots and the refusals of
`r()`. Helpers: `local_user_lean()` (a `Fixture` module under a path with
a space and `é`), `dir_fingerprint()`, `diff_inputs_fixture()`
(`helper-lean-as.R`), `project_axioms()` (`helper-check.R`) and the
`post` argument of `expect_lean_runs_as_zutable()`
(`helper-lean-run.R`).

Stage 6 adds `golden/steps/` and `test-golden-steps.R` (`distinct`,
`sort`, `limit` and `join()` against the local executor and DuckDB; a
case records each named input, so a join's has `x` and `y`), the steps
plans in `test-translate-lean.R`, and `test-same.R` (`same()`'s
recording, refusals and statement; Lean: rewrites proven, false ones
replayed through `zutable` with both queries, two joins, `identical()`'s
`NA`, `NaN` and `-0`). `helper-duckdb.R` composes SQL from `zt_plan()`'s
nodes (`duck_plan_sql()`, `duck_join_sql()`) for every set,
`golden_run()` passes each input by name, `golden_schema()` gives a
golden input's schema, `golden_compare_set()` compares a whole set on an
engine, and `lean_harness()` runs plans of two inputs. `same_schema()`
(`helper-check.R`) live in helpers because the shuffle reorders a test
file's top-level code.

D25 and D26 (#26, #22) add, in `test-same.R`, the `ok` conjunct's text
and proof module, the replay naming the query that raised, and in Lean
the two reproducers (an `int32` overflow, a join's `multiple = "error"`)
found false and replayed, a computed-and-dropped column that was proven
before the conjunct, and rewrites still proven; in `test-toolchain.R`,
`lake_run()`'s limit straddled with a sleeping stand-in (all OSes),
`check()`'s stopped proof, test, `Claims` and `Diff` runs with a scripted
one (not Windows), and a real proof stopped at 5 s; in `test-claims.R`,
`timeout`'s refusals. Helpers: `sleeping_lake()` and `scripted_lake()`
(`helper-lean.R`).

Stage 7 adds `test-proofs.R`: descriptions as Lean names and their
refusal, the alias file, `Claims.lean`'s statements, `user_lean()` with
`Proofs/`, `hand_mentions()`, the order of Lake runs and the report for
each hand outcome with `scripted_lake()`; Lean: design §1's risk query
through the three tiers, its hand proof checked (axioms against
`project_axioms()`) and broken after a query change, then proven again,
a proof of the statement before an `assume()`, one surviving a change,
one on the exact reading, one with `sorry`, and a change that makes the
claim false; the user's directory byte-identical throughout. Helpers:
`risk_schema()`, `risk_query()`, `local_proofs()` and `proof_file()`
(`helper-proofs.R`); the hand proof is
`fixtures/proofs/Proofs/loss_by_desk.lean`.

Stage 8 audits `.agents/assurance.md` against the tests and adds what the
audit and the coverage report found unreached: `test-manual.R` (the Rd
sources hold nothing beyond Latin-1, which the PDF manual cannot set,
#29; under R CMD check the installed Rd files, `rd_texts()` in
`helper-runner.R`, #44), the `int32` straddle on `date - date` and `round(x, -1)`, a
`having` with its own check and a level-1 `r()` node with a check in an
aggregate's argument run in Lean, tier 2 in R under assumptions, the
differential test's edges, a primitive under `lean_as()`, and more of the
table reader's refusals. Coverage with the Lean tests needs the source's
`tests/testthat` (they skip from an installed copy):
`covr::package_coverage(type = "none", code = 'testthat::test_dir("<root>/tests/testthat", package = "zuproof", load_package = "installed")')`.

Stage 11's model and claims fixes (D29 to D33) add, in `test-claims.R`,
bare names refused and `..x` read once (in a fresh environment, so the
session's variables play no part), its value text under hostile
options, `unmodelled` and the files of a `sum()` query, and the report's
tier-2 and `values` lines; in `test-translate.R`, one axiom per call and
the group key in an aggregate and `having`; and in Lean: two calls of
one R code found apart (`test-lean-as.R`, also the group key run against
`zutable` on a `float64` key), #35's hand proof broken and the claim
found false in `zutable` (`test-proofs.R`), and tier 2 after an exact
proof, false or still proven (`test-axioms.R`). `lean/Test/Aggregate`
and `lean/Test/String` check what no proof can use.

Stage 11's untrusted-Lean fixes (D34 to D37) add `test-kernel.R` (the
hex of names both ways, under a hostile locale; `kernel_read()` on
answers and its refusals; the allow-list by component), and in
`test-proofs.R` the scripted Lake runs of the kernel flow and, in Lean,
#37's `<` override (claims found false, the hand proof broken), #38's
redefined `#print axioms`, a theorem added with `debug.skipKernelTC`
(`leanchecker` refuses it) and rewritten axiom summaries, and #59's
`native_decide` and user axiom; in `test-lean-as.R`, a script proof on a
`lean_as()` definition's axiom not proven. `kernel_says()`
(`helper-lean.R`) writes an answer for `scripted_lake()`;
`project_axioms()` takes a `module`; `local_proofs()` writes other
modules beside `Proofs/`. `check()`'s log starts with `build ZuProof
zuproof_kernel`.

## Continuous integration

Calls the shared r-actions workflows `r-cmd-check.yml`, `coverage.yml`,
`assurance.yml` (with `ungated-jobs: fail`) and `cran-release.yml`, plus the
scaffold's own `pkgdown.yaml`. `zutable` is installed by every job from
`Remotes:` (pak, with the job's `GITHUB_PAT`). The package's own
`lean.yaml` installs elan, caches `~/.elan` and `lean/.lake`, runs
`lake build` and `lake test`, sets up R, fails when `tools/golden.sh`
changes the committed `lean/Golden/Gen/` or goldens, runs
the Lean tests from R (`test-translate-lean.R`, `test-claims.R`,
`test-same.R`, `test-axioms.R`, `test-lean-as.R`, `test-proofs.R`,
`test-toolchain.R`, and `test-runner.R` and `test-manual.R`, which read
`tools/` and `man/` of the source) with
`ZUPROOF_LEAN_REQUIRED=true`, and runs
`tools/lake-timing.R`; it is gated by
r-actions' `changes.yml` (`skip-ci:lean` skips it). `platforms.yaml`
calls r-actions' `platforms.yml` on macOS and Windows, full profile only:
`tools/ci/platform.sh <os>` installs zuproof, installs elan with
`install_elan()` and runs the same Lean tests from R on that OS.
