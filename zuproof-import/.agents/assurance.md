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
| Lean model vs `zutable` DuckDB emitter | reference implementation: the core, vocab and float64 goldens through `zutable`'s SQL emitter on DuckDB, row for row | `tests/testthat/test-golden-duckdb.R` |
| `zt_vocab` (its `?vocabulary` page) to the vocabulary name table | reference implementation: the page `zutable` generates from `zt_vocab`, every entry and signature in scope; the Lean names the Lean compiler resolved in the goldens | `tests/testthat/test-vocab-table.R` |
| plan to Lean source | bytes the other side received: Lean compiles the source `lean_source()` writes for every golden plan and the snapshot plans, evaluates each on the golden inputs, echoes the input it read and prints the rows, compared row for row with `zutable`'s local executor on that input; names and text beyond ASCII round trip | `tests/testthat/test-translate-lean.R` (Lean test, run by `lean.yaml`) |
| claim to Lean theorem | round trip: a counterexample Plausible finds, read back as a data frame and run through `zutable`, violates the claim, and every one of its rows is needed for that (fails when the reader drops a row); equivalent inputs compared: each D15 form evaluated by `isTRUE()` in R on the golden results agrees with Lean's `decide` of the generated form on the same rows, across eleven plans, two of them on `float64` | `tests/testthat/test-claims.R` (Lean tests, run by `lean.yaml` and the platform legs) |
| Lean's printed tables to R data frames (counterexamples) | reference implementation: every golden file, written by the same Lean writer, read by `rsource_read()` equal to `read_golden()`'s `parse()` and `eval()`; values whose R spelling is known (`golden/writer.txt`); anything else the writer does not print refused | `tests/testthat/test-claims.R` |
| `lake` subprocess | bytes the other side received: a recording stand-in for `lake` echoes the arguments, working directory, `ELAN_HOME` and `LAKE_CACHE_DIR` it was given, with spaces and letters beyond ASCII, and the session's are restored after; the real `lake` runs `check()` in a cache directory with a space and `é` on Linux, macOS and Windows | `tests/testthat/test-toolchain.R`, `tools/ci/platform.sh` |
| elan release download | test vectors: the pinned SHA-256 of each asset; a fixture archive whose checksum differs is refused before anything runs or is installed, and an installed fixture writes only under the redirected `R_user_dir()` | `tests/testthat/test-install.R` |
| `#print axioms` output to the report | reference implementation: on fixture proofs with no axiom, Lean's own, one, several (a wrapped list, names in guillemets), `sorryAx` and a `native_decide` axiom, the set `axioms_read()` reads from `#print axioms` equals the set `Lean.collectAxioms` returns; a report's list equals `Lean.collectAxioms` of the proven theorem in `check()`'s project (design §1's claim on the exact reading, `ZuProof.float64_exact` and Lean's own; a float64 key on `Float`, Lean's own); recorded outputs, `lake build`'s included | `tests/testthat/test-axioms.R` (Lean tests, run by `lean.yaml`) |
| R function vs `lean_as()` definition | equivalent inputs compared: R function and Lean definition on random inputs | gap #20 |
<!-- markdownlint-enable MD013 -->

## Limits

One row per limit the package enforces. "Straddled by" is the test of
`limit - 1`, `limit` and `limit + 1` on every path that reaches it.

| Limit | Unit | Straddled by |
| --- | --- | --- |
| `int32` range | integer value | `tests/testthat/test-golden-vocab.R` ("int32 overflow errors at +-2147483647 +- 1"): `+`, `-`, `*` and `cast()` from text at `limit - 1`, `limit`, `limit + 1` at both ends, in the model and the local executor; DuckDB in `test-golden-duckdb.R` |
