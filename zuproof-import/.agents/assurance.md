# Assurance

How this package meets the shared `assurance.md` rules. CI checks this
file (r-actions `assurance.yml`), so keep the headings and table
columns as they are.

- **Statuses:** a cell is a fact, `gap #<issue>` or `n/a: <reason>`.

## Kinds

`spec` `emits`

spec: the Lean model implements zutable's documented semantics.
emits: the package writes Lean source and Lake projects that Lean reads.
There is no C layer, so it is not compiled; no object outlives a call, so
it has no lifecycle. The output of Lean it parses (the axiom listing and
counterexamples) comes from the user's own toolchain, and has an oracle
row below.

## Boundaries

One row per boundary the package crosses. An oracle knows the answer:

- a conformance suite or test vectors;
- a reference implementation;
- a round trip;
- equivalent inputs compared;
- the bytes the other side received.

"No crash" is not an oracle.

<!-- markdownlint-disable MD013 -->
| Boundary | Oracle | Carried by |
| --- | --- | --- |
| Lean model vs `zutable` local executor: `filter`, `project`, `aggregate` with `sum` and `count`, on `int32`, `float64`, `string`, `bool` | reference implementation: golden rows from the model, row for row; goldens regenerated equal to the committed ones by `lean.yaml` | `tests/testthat/test-golden-core.R` |
| Lean model vs `zutable` local executor: every other `zt_vocab` entry on `bool`, `int32`, `string`, `date` | reference implementation: golden rows from the model, row for row, and the value error where the model has no result; goldens regenerated equal to the committed ones by `lean.yaml`; disagreements filed in `zutable` and skipped naming the issue (design §7) | `tests/testthat/test-golden-vocab.R` |
| Lean model vs `zutable` local executor: every `zt_vocab` entry on `float64`, and the mixed `int32` and `float64` signatures, keys included (Stage 5a) | reference implementation: golden rows from the model, row for row, on inputs with `NA`, `NaN`, both infinities, `-0`, subnormal and near-overflow values and `round()` ties; the value error where the model has no result; goldens regenerated equal to the committed ones by `lean.yaml` | `tests/testthat/test-golden-float64.R` |
| Lean model vs `zutable` local executor: `distinct`, `sort`, `limit` and `join()` (Stage 6) | reference implementation: golden rows from the model, row for row, on inputs with rows equal in every column, repeated and `NA` keys, `NaN`, both zeros and infinities, text beyond ASCII, a row of `x` matching two of `y`, `limit = 3` at 0, 2, 3 and 4 rows, every `how`, `multiple` and `na_equal`; the model's multiple error expected as `zutable_multiple_error`; goldens regenerated equal to the committed ones by `lean.yaml` | `tests/testthat/test-golden-steps.R` |
| Lean model vs `zutable` DuckDB emitter | reference implementation: the core, vocab, float64 and steps goldens through `zutable`'s SQL emitter on DuckDB, row for row, the SQL composed from `zt_plan()`'s nodes | `tests/testthat/test-golden-duckdb.R`, `tests/testthat/test-golden-steps.R` |
| `zt_vocab` (its `?vocabulary` page) to the vocabulary name table | reference implementation: the page `zutable` generates from `zt_vocab`, every entry and signature in scope; the Lean names the Lean compiler resolved in the goldens | `tests/testthat/test-vocab-table.R` |
| plan to Lean source | bytes the other side received: Lean compiles the source `lean_source()` writes for every golden plan and the snapshot plans, evaluates each on the golden inputs, echoes the input it read and prints the rows, compared row for row with `zutable`'s local executor on that input; names and text beyond ASCII round trip | `tests/testthat/test-translate-lean.R` (Lean test, run by `lean.yaml`) |
| `same()` and `same_total()` to a Lean theorem on two queries | round trip: a counterexample Plausible finds, read back and run through `zutable` with both queries, gives them different rows (or totals), also for two joins of two tables, or `zutable` raising in the second query where the first gives a result (D25: an `int32` overflow the rewrite adds, `zutable_value_error`; a join's `multiple = "error"`, `zutable_multiple_error`), checked by running both queries on it by hand; a rewrite that only moves a filter before a checked `select` proven, its `ok` part included; reference implementation: R's `identical()` (`same_rows()`) on `NA`, `NaN` and `-0`, against which the statement's `Zt.key64` equality is checked by a pair that differs only in `-0` (tested, never false; false when the statement compares bits) and one that differs in `NA` against `NaN` (false) | `tests/testthat/test-same.R` (Lean tests, run by `lean.yaml`) |
| claim to Lean theorem | round trip: a counterexample Plausible finds, read back as a data frame and run through `zutable`, violates the claim, and every one of its rows is needed for that (fails when the reader drops a row); equivalent inputs compared: each D15 form evaluated by `isTRUE()` in R on the golden results agrees with Lean's `decide` of the generated form on the same rows, across eleven plans, two of them on `float64` | `tests/testthat/test-claims.R` (Lean tests, run by `lean.yaml` and the platform legs) |
| Lean's printed tables to R data frames (counterexamples) | reference implementation: every golden file, written by the same Lean writer, read by `rsource_read()` equal to `read_golden()`'s `parse()` and `eval()`; values whose R spelling is known (`golden/writer.txt`); anything else the writer does not print refused | `tests/testthat/test-claims.R` |
| `lake` subprocess | bytes the other side received: a recording stand-in for `lake` echoes the arguments, working directory, `ELAN_HOME` and `LAKE_CACHE_DIR` it was given, with spaces and letters beyond ASCII, and the session's are restored after; the real `lake` runs `check()` in a cache directory with a space and `é` on Linux, macOS and Windows | `tests/testthat/test-toolchain.R`, `tools/ci/platform.sh` |
| elan release download | test vectors: the pinned SHA-256 of each asset; a fixture archive whose checksum differs is refused before anything runs or is installed, and an installed fixture writes only under the redirected `R_user_dir()` | `tests/testthat/test-install.R` |
| `#print axioms` output to the report | reference implementation: on fixture proofs with no axiom, Lean's own, one, several (a wrapped list, names in guillemets), `sorryAx` and a `native_decide` axiom, the set `axioms_read()` reads from `#print axioms` equals the set `Lean.collectAxioms` returns; a report's list equals `Lean.collectAxioms` of the proven theorem in `check()`'s project (design §1's claim on the exact reading, `ZuProof.float64_exact` and Lean's own; a float64 key on `Float`, Lean's own); recorded outputs, `lake build`'s included | `tests/testthat/test-axioms.R` (Lean tests, run by `lean.yaml`) |
| R function vs its `r()` translation (a `lean_as()` definition, or its body read as vocabulary) | equivalent inputs compared: before any proof, the R function through `zutable`'s own `r()` and the Lean definition on the same 10000 inputs (D21's edge grid crossed, then random bits), bit for bit, and on the inputs reversed; the test stops `check()` when the definition is altered on one input (`-0`), on `NA` against `NaN`, on a function that is not row-wise, and on a level-3 body R evaluates otherwise than `zutable` (`ifelse()` at `NaN`, compared with `zutable` running the body inline); the comparison checked on `NaN` payloads, `NA` and `-0`; the inputs checked for every D21 edge and their count | `tests/testthat/test-lean-as.R` (Lean tests, run by `lean.yaml`), `lean/Test/Differential.lean` |
| level-1 `r()` node to Lean axiom (a function of whole columns) | reference implementation: each axiom replaced by a Lean definition of the R code it stands for, the query compiled and run on the golden inputs, compared row for row with `zutable`'s local executor (whole column, per group in an aggregate, one value recycled, with an `int32` check); round trip: a claim true row-wise and false on the column is found false by tier 2 in R and its counterexample replayed through `zutable` | `tests/testthat/test-lean-as.R` (Lean tests, run by `lean.yaml`) |
| hand proof to the report (`Proofs/<query>.lean`, D27) | reference implementation: Lean's kernel, which checks `claimN_hand : <the statement as generated now> := Proof.«…»`; the report's axioms equal `Lean.collectAxioms` of that theorem and of the user's own (none beyond Lean's three for design §1's "no desk is NA"; `ZuProof.float64_exact` on the exact reading; `sorryAx` for a `sorry`); round trip: a query edited so the proof no longer builds reports `broken` and, edited back, `proven`, a theorem of the statement before an assumption was added reports `broken` (`type`) while its file builds, a change the proof survives stays `proven`, and a claim the edit made false is `false` with its counterexample replayed through `zutable`; the probe's four answers in `lean/Test/Hand.lean`; bytes the other side received: the user's directory, `Proofs/` included, has the same size and MD5 per file after every `check()` | `tests/testthat/test-proofs.R` (Lean tests, run by `lean.yaml` and the platform legs), `lean/Test/Hand.lean` |
| user Lean directory to the Lake project (`check(lean = )`) | bytes the other side received: every file under the directory, hidden ones included, has the same size and MD5 after `check()`, with a space and `é` in its path; the project's lakefile holds the directory as `srcDir` and its module's `.olean` is in the project | `tests/testthat/test-lean-as.R` (Lean test, run by `lean.yaml`) |
<!-- markdownlint-enable MD013 -->

## Limits

One row per limit the package enforces. "Straddled by" is the test of
`limit - 1`, `limit` and `limit + 1` on every path that reaches it.

| Limit | Unit | Straddled by |
| --- | --- | --- |
| differential test inputs (`lean_as_inputs`, 10000) | input rows | `lean/Test/Differential.lean`: 169, 170 and 171 rows around a 170-row grid, the grid first, 9999, 10000 and 10001 rows, and 10000 from a grid of 83521; `tests/testthat/test-lean-as.R`: 10000 rows read back in R |
| a `limit` step's `n` (the model's `limit`) | rows | `tests/testthat/test-golden-steps.R`: `limit = 3` on tables of 2, 3 and 4 rows, and 0, against the local executor and DuckDB |
| a join's `multiple = "error"` (`guardMultiple`) | matches of one row | `tests/testthat/test-golden-steps.R`: `join_error` and `join_right_error` with rows of 0, 1 and 2 matches (`specials`, `duplicates`), the error expected as `zutable_multiple_error` locally and on DuckDB |
| `check()`'s time limit (`timeout`, 120 by default; D26) | wall-clock seconds per proof or test run | `tests/testthat/test-toolchain.R`: `lake_run()` on a stand-in `lake` that sleeps 1 s and 6 s around a 3 s limit (a wall clock is not straddled at ±1 s on a shared runner, where a Windows shell takes a second to start): status and output kept below it; above it status 124, `timed_out`, output up to the limit kept, stopped before 6 s, and the stand-in's child stopped with it (its marker never written); a `lake` that exits 124 at once not read as stopped; 0 and `Inf` no limit; on Linux, macOS and Windows. `check()` with a scripted `lake` (not Windows): a proof, a test, the `Claims` build and a `Diff` build stopped at a 2 s limit, the dependencies' build at 3 s not; with real Lean, an exact-reading proof stopped at 5 s and the claim then found false by its test |
| `int32` range | integer value | `tests/testthat/test-golden-vocab.R` ("int32 overflow errors at +-2147483647 +- 1"): `+`, `-`, `*` and `cast()` from text at `limit - 1`, `limit`, `limit + 1` at both ends, in the model and the local executor; DuckDB in `test-golden-duckdb.R` |
