# Assurance

How this package meets the shared `assurance.md` rules. CI checks this
file (r-actions `assurance.yml`), so keep the headings and table
columns as they are.

- **Statuses:** a cell is a fact, `gap #<issue>` or `n/a: <reason>`.
- **Kinds:** delete the ones that do not apply.
- **Tables:** delete a table only when no kind requires it.

Written 2026-11-17 in Stage 0, before any code beyond the scaffold. Every
row comes from [design.md](design.md), [design-kernel.md](design-kernel.md)
and [roadmap.md](roadmap.md), so almost every cell is a gap naming the
stage issue whose pull request turns it into a fact.

## Kinds

`compiled` `lifecycle` `spec` `emits`

<!-- Evidence: compiled, src/ from the first commit (design §6.4) and the
kernel (design-kernel §4); lifecycle, the materialised table updated in
place through zt_commit() (design §6.4) and the kernel's ALTREP sorted
values (design-kernel §4.1). spec and emits came with the proofs joined
from zuproof in 0.2.0 (design §21, design-proof.md): the Lean model
implements zutable's documented semantics, and the proof code writes Lean
source and Lake projects that Lean reads. The output of Lean it parses
(the answers of its own executable, zuproof_kernel, and counterexamples)
comes from the user's own toolchain and has an oracle row below; the
user's Lean modules are read by Lean, and proof_check() does not trust
what they prove (design-proof D34 to D37). Not untrusted-input: files are
parsed by qio, zucsv and zuarrow, not here. -->

## Required checks

`Where` names the workflow file under `.github/workflows/` that runs the
check. Add `(own)` when that workflow is the package's own rather than a
call to r-actions.

| Check         | Status  | Where              |
| ------------- | ------- | ------------------ |
| sanitizers    | done    | native-checks.yaml |
| valgrind      | done    | native-checks.yaml |
| rchk          | done    | native-checks.yaml |
| gctorture     | done    | gctorture.yaml     |
| analyzers     | done    | native-checks.yaml |
| alloc-failure | done    | alloc-failure.yaml |
| mutation      | done    | mutation.yaml      |

Stage 3 (#5) wired the native checks and `alloc-failure` on 2026-11-17,
ahead of the roadmap's Stage 6: `cast()` between text and doubles needs
zufast's correctly rounded parser and shortest formatter, the package's
first C (src/numbers.c). `tools/alloc-exercise.R` reaches both routines.
Stage 9 (#11) wired `mutation` on 2026-11-17 over the kernel's C tests
(tests/c), the first C that builds without R; `platforms.yaml` builds and
runs them on every OS, under ASan and UBSan on Linux.
Stage 15 (#17) added `fuzz.yaml` on 2026-11-19, although the package is
not `untrusted-input`: the kernel's fuzz target (tools/fuzz/) holds groups,
sort, join and reduce to invariants and to second routes, with an
equality of its own, on random key tables of every kind. The same stage
added tests/testthat/test-abi.R (the shared object exports
`R_init_zutable` only) and the consumer fixture, tools/zutabletest, built
by tools/ci/consumer.sh on every OS against the installed header and run
with zutable removed from the library.

Stage 17 (#19) read the gap lists on 2026-11-19.

- **Native coverage.** `coverage.yaml` now runs with `native: true`.
  - The routines' own argument checks, which the R layer never trips, are
    tested in tests/testthat/test-native-guards.R. That file also checks
    that a refused commit writes nothing.
  - The ALTREP class's element, inspect and order paths are tested in
    test-altrep.R.
  - The Get_region methods were removed: base R asks for a region only
    when Dataptr_or_null returns NULL, which this class never does.
  - What the lists still show:
    - The header's static inline functions are reported once per
      translation unit, so a copy that one unit never calls is listed as
      never entered, while another unit runs it in full.
    - numbers.c:30 is a short-circuit no input can take the other way.
    - `zt_str_dataptr_or_null` cannot be reached from base R.
- **Fuzz reach.** The hour's corpus reached 98.6% of the lines of
  tools/fuzz/invariants.c. `fuzz.yaml` holds it to `reach-floor: 97`. The
  unreached lines are the abort macro and `cmp_valid`'s returns, which
  coverage maps to lines no input runs. That floor is over the harness,
  not the kernel; Stage 20 below measures the headers.
- **Mutation.**
  - Earlier runs dropped test-sort, whose warm-up outran Mull's
    per-mutant timeout. The binaries now build with `ZT_TEST_QUICK`
    (sweeps to 20,000 records, quadratic checks to 1,025), the timeout is
    120 s, and the fuzz driver runs as a seventh binary.
  - Run 44490032510 killed 834 mutants. 235 survived every binary.
  - Mutants that were real gaps, now killed, each applied by hand first
    and seen failing:
    - reduce.h:115, the NA bit test (test-reduce.c now has its own
      oracle, without the kernel's `zt_f64_is_na`);
    - reduce.h:136, rounding past DBL_MAX;
    - groups.h:100, the group starts;
    - key.h:125, keys of zero columns;
    - sort.h:518, a NaN beside numbers wrongly sent to the hash fallback.
  - Mull mutates only the header. The new R tests were seen failing on
    hand-made mutants of src/: the frozen check of commit.c and the int
    Elt of altrep.c.
  - The rest are of three kinds:
    - **Equivalent:**
      - the size and range thresholds that choose between insertion,
        counting, pdqsort, LSD, MSD and ska sort (hybrid.inc, radix.inc's
        digit clamps), and the ports' own heuristics (pivot choice,
        partition balance, pattern breaking, run detection);
      - the order of the multikey quicksort's recursion, and its pivot
        (strsort.h);
      - hash mixing (key.h:56, 66), prefetch distance, table capacity and
        load limit (groups.h, join.h, table.h);
      - the partitioner's sizing and estimates (partition.h);
      - zero-length compares, and `kmin`, which is always 0 in
        `zt_counting`;
      - scratch sizing, including sort.h:100, whose permutation buffer is
        written only after the counts it would overlap are used;
      - reduce.h:104, 230 and 244, where a count is used as a flag, and
        243, ties on int max.
    - **Out of bounds:** loop bounds turned from `<` to `<=` read or write
      one past the end. Only ASan sees them, and the C tests run under it
      in `platforms.yaml`.
    - **Faster or slower only:** a bound changed so that the work is
      redone, such as the multikey quicksort resuming from byte `d - 1`.
  - None is left as a gap.

Stage 20 (#22) acted on the review of 2026-11-26.

- **Native coverage.** The hash table's growth, one-pass and partitioned,
  is driven past its estimate against `match()` in test-grp-property.R
  (#70). The key routines' remaining argument checks (row limit, unequal
  lengths, unsupported kinds) are reached in test-native-guards.R (#71).
- **Mutation.** reduce.h's `< -DBL_MAX` and sort.h's `any_missing` for a
  kind it cannot order are killed by test-reduce.c, test-sort.c and
  test-grp-reduce.R, each mutant applied by hand and seen failing (#76).
  The hand mutants of R/ that survived (a zero-length value, a row past
  the last in `[<-`, `cast()` to `timestamp("ns")`, the update routes'
  length rule, the key limit at 2³¹ − 1) are killed by tests in
  test-replace.R, test-cast.R, test-update.R and test-grp.R (#77).
- **Oracles.** The plan's schemas are checked against types and
  nullability derived by hand per clause in test-plan.R (#72). The
  executor differential has int64, enum, zoned-timestamp and struct
  columns (#78). DuckDB compares `date_trunc()` and the date parts over
  UTC timestamps, and through its ICU extension in eight zones; the ICU
  tests run where `ZUTABLE_DUCKDB_ICU=true`, which the native coverage
  run sets, and skip elsewhere (#78). dplyr is in Suggests, so the full
  legs run test-explain.R's dplyr test (#75). On 2026-12-18 (#120, #121,
  #127, #132) every `cast()` with a SQL spelling is run on edge values of
  its source type, locally and in DuckDB, and must give the same value or
  an error on both: test-vocabulary-duckdb.R. Aggregates of a constant are
  compared with DuckDB's (#126), and the vocabulary's sample strings hold
  U+FFFE and U+FFFF (#129).
- **Fuzz reach.** fuzz.yml reports reach over its compiled `sources`,
  invariants.c, and cannot name the headers. tools/fuzz/reach.sh replays
  the committed corpus (tools/fuzz/corpus, 13 inputs chosen by coverage
  from 1,500) over the headers and fails below 70%; it reached 71.3% of
  their 1,717 lines on 2026-11-26 and runs on macOS in platforms.yaml.
  c-tests.sh replays the corpus on every platform, and fuzz.yaml seeds
  from it (#73). Outside the harness: strsort.h, the distinct-key
  estimator, more than 1,024 rows and string encodings, which the kernel
  compares as bytes.
- **Floors.** Coverage fails under 90% (#92). alloc-failure has no
  `min-target-hits`: its output cannot tell a failure inside zutable.so
  from one in R, since `Rf_allocVector()`'s error names no call
  (gap #92).
- **R 4.2.** An Ubuntu R 4.2 leg in the full profile checks the
  `Depends` floor and builds altrep.c's branch for R before 4.5 (D64,
  #74).

## Boundaries

One row per boundary the package crosses. An oracle knows the answer:

- a conformance suite or test vectors;
- a reference implementation;
- a round trip;
- equivalent inputs compared;
- the bytes the other side received.

"No crash" is not an oracle.

The rows are zuproof's 21, joined with it in 0.2.0 (#143), under the
proof suite's file names.

<!-- markdownlint-disable MD013 -->
| Boundary | Oracle | Carried by |
| --- | --- | --- |
| Lean model vs `zutable` local executor: `filter`, `project`, `aggregate` with `sum` and `count`, on `int32`, `float64`, `string`, `bool` | reference implementation: golden rows from the model, row for row; goldens regenerated equal to the committed ones by `lean.yaml` | `tests/testthat/test-proof-golden-core.R` |
| Lean model vs `zutable` local executor: every other `zt_vocab` entry on `bool`, `int32`, `string`, `date` | reference implementation: golden rows from the model, row for row, and the value error where the model has no result; goldens regenerated equal to the committed ones by `lean.yaml`; disagreements filed in `zutable` and skipped naming the issue (design §7) | `tests/testthat/test-proof-golden-vocab.R` |
| Lean model vs `zutable` local executor: every `zt_vocab` entry on `float64`, and the mixed `int32` and `float64` signatures, keys included (Stage 5a) | reference implementation: golden rows from the model, row for row, on inputs with `NA`, `NaN`, both infinities, `-0`, subnormal and near-overflow values and `round()` ties; the value error where the model has no result; goldens regenerated equal to the committed ones by `lean.yaml` | `tests/testthat/test-proof-golden-float64.R` |
| Lean model vs `zutable` local executor: `distinct`, `sort`, `limit` and `join()` (Stage 6) | reference implementation: golden rows from the model, row for row, on inputs with rows equal in every column, repeated and `NA` keys, `NaN`, both zeros and infinities, text beyond ASCII, a row of `x` matching two of `y`, `limit = 3` at 0, 2, 3 and 4 rows, every `how`, `multiple` and `na_equal`; the model's multiple error expected as `zutable_multiple_error`; goldens regenerated equal to the committed ones by `lean.yaml` | `tests/testthat/test-proof-golden-steps.R` |
| Lean model vs `zutable` DuckDB emitter | reference implementation: the core, vocab, float64 and steps goldens through `zutable`'s SQL emitter on DuckDB, row for row, the SQL composed from `zt_plan()`'s nodes; a missing emitter is an error, never a skip (seen failing as a skip, #181) | `tests/testthat/test-proof-golden-duckdb.R`, `tests/testthat/test-proof-golden-steps.R`, `tests/testthat/test-proof-helper-golden-known.R` |
| `zt_vocab` (its `?vocabulary` page) to the vocabulary name table | reference implementation: the page `zutable` generates from `zt_vocab`, every entry and signature in scope; the Lean names the Lean compiler resolved in the goldens | `tests/testthat/test-proof-vocab-table.R` |
| plan to Lean source | bytes the other side received: Lean compiles the source `lean_source()` writes for every golden plan and the snapshot plans (a `having` with an `int32` check of its own among them), evaluates each on the golden inputs, echoes the input it read and prints the rows, compared row for row with `zutable`'s local executor on that input; names and text beyond ASCII round trip | `tests/testthat/test-proof-translate-lean.R` (Lean test, run by `lean.yaml`) |
| `proof_same()` and `proof_same_total()` to a Lean theorem on two queries | round trip: a counterexample Plausible finds, read back and run through `zutable` with both queries, gives them different rows (or totals), also for two joins of two tables, or `zutable` raising in the second query where the first gives a result (D25: an `int32` overflow the rewrite adds, `zutable_value_error`; a join's `multiple = "error"`, `zutable_multiple_error`), checked by running both queries on it by hand; a rewrite that only moves a filter before a checked `select` proven, its `ok` part included; reference implementation: R's `identical()` (`same_rows()`) on `NA`, `NaN` and `-0`, against which the statement's `Zt.key64` equality is checked by a pair that differs only in `-0` (tested, never false; false when the statement compares bits) and one that differs in `NA` against `NaN` (false) | `tests/testthat/test-proof-same.R` (Lean tests, run by `lean.yaml`) |
| claim to Lean theorem | round trip: a counterexample Plausible finds, read back as a data frame and run through `zutable`, violates the claim, and every one of its rows is needed for that (fails when the reader drops a row); equivalent inputs compared: each D15 form evaluated by `isTRUE()` in R on the golden results agrees with Lean's `decide` of the generated form on the same rows, across eleven plans, two of them on `float64` | `tests/testthat/test-proof-claims.R` (Lean tests, run by `lean.yaml` and the platform legs) |
| Lean's printed tables to R data frames (counterexamples) | reference implementation: every golden file, written by the same Lean writer, read by `rsource_read()` equal to `read_golden()`'s `parse()` and `eval()`; values whose R spelling is known (`golden/writer.txt`); anything else the writer does not print refused, a table whose types are right and whose column is renamed or of another R type included | `tests/testthat/test-proof-claims.R` |
| `lake` subprocess | bytes the other side received: a recording stand-in for `lake` echoes the arguments, working directory, `ELAN_HOME` and `LAKE_CACHE_DIR` it was given, with spaces and letters beyond ASCII, and the session's are restored after; the real `lake` runs `proof_check()` in a cache directory with a space and `é` on Linux, macOS and Windows, with the elan home `platform-lean.sh` hands them read from `zutable:::elan_dir()`, so it is the one `install_elan()` installed (#178) | `tests/testthat/test-proof-toolchain.R`, `tools/ci/platform-lean.sh`, `tests/testthat/test-proof-runner.R` |
| `proof_check()`'s lakefile to the `ZuProof` it fetches (D28) | reference implementation: git, whose `diff` of the pinned commit's `lean/` against the checkout's is empty (a full clone in `lean.yaml`; seen failing with a commit whose `lean/` differs and with one that does not exist); round trip: `lake update` of the lakefile `proof_check()` writes resolves `zuproof` from GitHub to the pinned commit, recorded in the manifest, with `ZuProof.lean` checked out | `tests/testthat/test-proof-toolchain.R` (the resolution a Lean test needing the network, run by `lean.yaml` and the platform legs) |
| elan release download | test vectors: the pinned SHA-256 of each asset; a fixture archive whose checksum differs is refused before anything runs or is installed, and an installed fixture writes only under the redirected `R_user_dir()` | `tests/testthat/test-proof-install.R` |
| Lean's kernel to the report (`zuproof_kernel`, D35) | reference implementation: a report's axioms equal `Lean.collectAxioms` of the proven theorem in `proof_check()`'s project (design §1's claim on the exact reading, `ZuProof.float64_exact` and Lean's own; a float64 key on `Float`, Lean's own; a hand proof's own theorem, and a lifted one's); the executable's answers on fixture statements and proofs (no proof, the statement, the exact reading's, another type, a universe the kernel refuses, `sorry`, an axiom of the user's, `native_decide`, a lift) in `lean/Test/Kernel.lean`; equivalent inputs compared: names in hex both ways with guillemets, commas, brackets and letters beyond ASCII, the same under a hostile locale; strict reading: an answer missing, repeated, out of order, with an unknown status, without `done`, or with a name that is not hex refused (`zutable_proof_lean_error`); the attacks it answers seen failing on the code before it: a proof file that redefines `#print axioms` (its `sorryAx` listed, and the proof broken) and one that rewrites the axiom summaries Lean stores (its own `#print axioms` fooled, the report not) | `tests/testthat/test-proof-kernel.R`, `tests/testthat/test-proof-axioms.R`, `tests/testthat/test-proof-proofs.R` (Lean tests, run by `lean.yaml` and the platform legs), `lean/Test/Kernel.lean` |
| the user's modules to Lean's kernel (`leanchecker`, D36) | reference implementation: Lean's kernel replaying every declaration of the modules a proof rests on; a hand proof whose theorem was added with `debug.skipKernelTC` (a false claim) is broken (`kernel`) and the claim found false with its counterexample replayed through `zutable`, seen failing on the code before it; a refusal and a run past the time limit read from a scripted `lake` | `tests/testthat/test-proof-proofs.R` (Lean test, run by `lean.yaml` and the platform legs) |
| the axioms a proof may rest on (D37, #59) | reference implementation: the axiom names Lean's kernel collects, compared by component with the query's own, Lean's three and `ZuProof.float64_exact`; a hand proof on `sorry`, `native_decide` or an axiom of the user's is broken and tested, and a proof by the script on an axiom in a `lean_as()` definition is not proven, each seen failing on the code before it | `tests/testthat/test-proof-kernel.R`, `tests/testthat/test-proof-proofs.R`, `tests/testthat/test-proof-lean-as.R` (Lean tests, run by `lean.yaml`) |
| the user's modules to the generated ones (D34, #37) | equivalent inputs compared: with a module that makes `<` on `Int` always hold beside the query, a false claim is found false by tier 2 with its counterexample replayed through `zutable`, and a hand proof that imports it is broken; `Query.lean` imports none of the user's modules without a `lean_as()` node, and does with one; seen failing on the code before it | `tests/testthat/test-proof-proofs.R`, `tests/testthat/test-proof-lean-as.R` (Lean tests, run by `lean.yaml`) |
| R function vs its `r()` translation (a `lean_as()` definition, or its body read as vocabulary) | equivalent inputs compared: before any proof, the R function through `zutable`'s own `r()` and the Lean definition on the same 10000 inputs (D21's edge grid crossed, then random bits), bit for bit, and on the inputs reversed; the test stops `proof_check()` when the definition is altered on one input (`-0`), on `NA` against `NaN`, on a function that is not row-wise, and on a level-3 body R evaluates otherwise than `zutable` (`ifelse()` at `NaN`, compared with `zutable` running the body inline); the comparison checked on `NaN` payloads, `NA` and `-0`; Lean giving no value (an `int32` overflow) where R gives one is a difference, and a function that fails on the inputs reversed is not row-wise; the inputs checked for every D21 edge and their count; since the comparison is on its own inputs, not the query's columns, the columns a call passes are checked apart, a primitive's in the order of the call | `tests/testthat/test-proof-lean-as.R` (Lean tests, run by `lean.yaml`), `lean/Test/Differential.lean` |
| level-1 `r()` node to Lean axiom (a function of whole columns) | reference implementation: each axiom replaced by a Lean definition of the R code it stands for, the query compiled and run on the golden inputs, compared row for row with `zutable`'s local executor (whole column, per group in an aggregate, one value recycled, with an `int32` check on a row and in an aggregate's argument); round trip: a claim true row-wise and false on the column is found false by tier 2 in R and its counterexample replayed through `zutable`; tier 2 in R discards a table the assumptions reject (`unknown` when none is left), and shrinks a counterexample only within them | `tests/testthat/test-proof-lean-as.R` (Lean tests, run by `lean.yaml`), `tests/testthat/test-proof-claims.R` |
| hand proof to the report (`Proofs/<query>.lean`, D27) | reference implementation: Lean's kernel, which adds `<the statement as generated now> := Proof.«…»` in `zuproof_kernel` (D35); the report's axioms equal `Lean.collectAxioms` of the user's theorem (none beyond Lean's three for design §1's "no desk is NA"), and on the exact reading of it and `LiftN`'s theorem (`ZuProof.float64_exact`); a `sorry` breaks it (D37); round trip: a query edited so the proof no longer builds reports `broken` and, edited back, `proven`, a theorem of the statement before an assumption was added reports `broken` (`type`) while its file builds, a change the proof survives stays `proven`, and a claim the edit made false is `false` with its counterexample replayed through `zutable`; the kernel's answers in `lean/Test/Kernel.lean`; bytes the other side received: the user's directory, `Proofs/` included, has the same size and MD5 per file after every `proof_check()` | `tests/testthat/test-proof-proofs.R` (Lean tests, run by `lean.yaml` and the platform legs), `lean/Test/Kernel.lean` |
| user Lean directory to the Lake project (`proof_check(lean = )`) | bytes the other side received: every file under the directory, hidden ones included, has the same size and MD5 after `proof_check()`, with a space and `é` in its path; the project's lakefile holds the directory as `srcDir` and its module's `.olean` is in the project | `tests/testthat/test-proof-lean-as.R` (Lean test, run by `lean.yaml`) |
<!-- markdownlint-enable MD013 -->

## Objects

One row per object that outlives the call that made it. "Sequences" is
the test of its out-of-order use (abort then read, use after end, use
after free). The guard columns name the test, or say why the guard
cannot apply.

<!-- markdownlint-disable MD013 -->
| Object | Sequences | Fork | Unwind | Owner |
| --- | --- | --- | --- | --- |
| Materialised `zutable`, updated in place by `zt_commit()` | aliases, a vector shared with a plain data frame, `copy()`, base replacements, updates after queries and chains, an error mid-block then more updates: tests/testthat/test-update-sequences.R; `:=`, the bracket's `update =`, `$<-`, `[[<-`, `[<-` and `[[<-` with a row refuse a frozen table and its alias: tests/testthat/test-freeze.R; `is.na<-` goes through the typed `[<-` and is refused too, and D43's routes (`within()`, `modifyList()`, `replace()`, `droplevels()`) return a plain data frame and write nothing (#79), and `attr<-`, `attributes<-` and `levels<-` bind a changed copy and leave the frozen table and its alias as they were (D60, #69): tests/testthat/test-freeze.R | n/a: holds no OS resource; a forked child gets its own copy-on-write pages | a failing third statement leaves the first two unapplied (value and schema errors): tests/testthat/test-update.R | n/a: every column is an R vector owned by R |
| Sorted values from `key_sort()` and `grp(sort = TRUE)$keys[[1]]` (ALTREP, src/altrep.c) | read then write (`is.unsorted()`, then `[<-` in place: the marks drop and `is.unsorted()` tells the truth), write to a string element, a copy written while the original is read: tests/testthat/test-altrep.R; `serialize()` and `saveRDS()` write the plain payload, no class and no marks, and a saved result reads back in an R without zutable (#80), and hand-built streams of the old ALTREP record with each malformed or lying state give the plain payload or a `zutable_value_error`, never a crash or a believed mark (#52): tests/testthat/test-altrep.R; base reads of marked values (`sort()`, `order()`, `is.unsorted()`, `anyNA()`, with `NA`s) equal those of an unmarked copy for every type, direction and `na.last` (#56), and a wrapper with false marks shows `is.unsorted()`, `sort()` and `anyNA()` answer from them: tests/testthat/test-altrep.R | n/a: holds no OS resource; a forked child gets its own copy-on-write pages | n/a: no native memory; the payload and the marks are R objects the wrapper references, freed by R's collector | a payload shared with the caller's vector or a copy is copied before any write, never changed: tests/testthat/test-altrep.R |
<!-- markdownlint-enable MD013 -->

## Limits

One row per limit the package enforces. "Straddled by" is the test of
`limit - 1`, `limit` and `limit + 1` on every path that reaches it.

<!-- markdownlint-disable MD013 -->
| Limit | Unit | Straddled by |
| --- | --- | --- |
| `POSIXct` instants as `timestamp("us")` | seconds from 1970, ±2³³ | tests/testthat/test-types.R: `posixct_to_us()` at ±(2³³ − 1), ±2³³ and ±(2³³ + 1); the same instants through `zutable()`, `as_zutable()`, `:=`, `$<-`, `cast()` from a string column and a string constant, and a string compared with a timestamp; and `cast()` from the last and the first whole day either side of the limit (#69) |
| `int32` arithmetic | value, ±(2³¹ − 1) | tests/testthat/test-vocabulary.R: int32 arithmetic is straddled at the overflow limit, and `round(x, digits)` at 2147483644, 2147483645 and 2147483646 (#118); tests/testthat/test-vocabulary-duckdb.R: `+`, `-`, `*`, `round()` and `date - date` driven to −2³¹, 2³¹ and either side, an error in DuckDB where it is one locally (#120) |
| Key and table length | rows, 2³¹ − 1 | tests/c/test-groups.c: table capacities for 2³¹ − 2, 2³¹ − 1 and around 7/8 of 2³¹; tests/testthat/test-grp.R: a key of 2³¹ rows is a `zutable_length_error`, and `zt_key_columns()`, every key route's check, takes 2³¹ − 1 rows and refuses 2³¹, on compact sequences (#77); tests/testthat/test-native-guards.R: `zt_grp()`, `zt_grp_sort()`, `zt_key_order()`, `zt_key_rank()` and `zt_strings_rank()` refuse 2³¹ rows before reading one (#71); a grouping of 2³¹ − 1 rows through R needs 16 GB: not run |
| Sort key packed with the row | key bits, 32 in one 64-bit word, 64 in 16 bytes, more in chunks of 64 | tests/c/test-sort.c: two keys of 31, 32 and 33 bits and of 63, 64 and 65 bits together, against a brute-force stable order; tests/testthat/test-key-order.R: three keys wider than 64 bits against `order()` |
| Counting sort's range | code values, fewer than the rows and fewer than 4096 | tests/c/test-sort.c: ranges n − 1, n and n + 1 at n = 3000, and 4095, 4096 and 4097 at n = 5000, against `qsort()` |
| The hybrid's size thresholds | records: 24 (leaf), 128 (Vergesort), 1000 (radix), 10⁶ (MSD pass) | tests/c/test-sort.c: every rung and the hybrid at 23, 24, 25, 127, 128, 129, 999, 1000, 1001, 10⁶ and 10⁶ + 1 against `qsort()`; tests/testthat/test-key-order.R: the same sizes and 1.1 × 10⁶ against `order(method = "radix")` |
| `grp(sort = TRUE)` sorting every row | rows, 10⁶; estimated distinct keys, 1% of rows | tests/c/test-sort.c: the rule at 10⁶ − 1, 10⁶ and 10⁶ + 1 rows and at 1% of 10⁶ − 1, exactly and + 1 distinct keys; tests/testthat/test-grp-sort.R: the route as R reaches it at 10⁶ − 1, 10⁶ and 10⁶ + 1 rows, and both routes against each other and base R |
| A join's pairs | pairs, 2³¹ − 1 | tests/testthat/test-grp-join.R: 2¹⁵ rows of `x` against 2¹⁶ equal keys of `y`, 2³¹ pairs, is a `zutable_length_error` on inner and left joins, raised from the count before any pair is written, while `multiple = "first"` and a semi join of the same keys succeed; 2³¹ − 1 is prime, so no join of equal keys reaches the limit exactly, and a result at or below it needs 16 GB of pairs: not run |
| `zt_reduce()`'s block | rows, 4096 a block | tests/c/test-reduce.c: 4095, 4096, 4097 and 10000 rows, every statistic and kind against a per-group loop, fused against alone; tests/testthat/test-grp-reduce.R: 4500 and 5000 rows against base R |
| The kernel's row loops at the row limit (#53) | rows, 2³¹ − 1: `zt_reduce()`'s block sweeps and the eight-row prefetch of `zt_groups_one()` and `zt_join_probe()` | tests/c/test-reduce.c: a count over 2³¹ − 1 rows and, with `ZT_TEST_LIMITS=all`, 2³¹ − 4097, 2³¹ − 4096 and 2³¹ − 2 rows and a double mean's second sweep at 2³¹ − 1; tests/c/test-groups.c: `zt_groups_one()` over 2³¹ − 1 rows and, with `ZT_TEST_LIMITS=all`, 2³¹ − 9, 2³¹ − 8 and 2³¹ − 2; each against the count it must give, ids read from a mapped sparse file (tests/c/zeros.h), red under UBSan before the fix; POSIX only, and not in the mutation build. `zt_join_probe()` writes a class per row, 8 GB at the limit, so it is fixed by the same rewrite (`i < n - 8`) and not run |
| The partitioner's threshold | estimated groups, 1,468,006.4 (a table of 8/7 slots of five bytes filling the 8 MiB L3); partitions of at most half of L2 and 16 bits | tests/c/test-groups.c: `zt_partition_bits()` at ⌊t⌋ − 1, ⌊t⌋, ⌈t⌉ and ⌈t⌉ + 1, and at 10⁷, 10⁹ and 10¹², against the bits worked out in the test (#69); tests/testthat/test-grp-property.R: forced and chosen partitions against the one-pass path and `match()` |
| The hash table's load | keys, 7/8 of the slots | tests/c/test-groups.c: 13, 14 and 15 distinct keys into 16 slots stop at 14, and repeats are taken below the limit and stopped at it (#69); tests/c/test-groups.c: capacities for 2³¹ − 2, 2³¹ − 1 and around 7/8 of 2³¹; tests/testthat/test-grp-property.R: a table that starts at 16 slots doubles past its estimate, one-pass and partitioned, against `match()` (#70) |
| The string sort's prefix and leaf | bytes, 8 (the packed prefix); strings, 16 (insertion leaf) | tests/c/test-strsort.c: strings of 0 to 23 bytes, zero bytes against the prefix's zero padding, and runs of 15, 16 and 17 strings, against `qsort()` with a full comparison |
| differential test inputs (`lean_as_inputs`, 10000) | input rows | `lean/Test/Differential.lean`: 169, 170 and 171 rows around a 170-row grid, the grid first, 9999, 10000 and 10001 rows, and 10000 from a grid of 83521; `tests/testthat/test-proof-lean-as.R`: 10000 rows read back in R |
| a `limit` step's `n` (the model's `limit`) | rows | `tests/testthat/test-proof-golden-steps.R`: `limit = 3` on tables of 2, 3 and 4 rows, and 0, against the local executor and DuckDB |
| a join's `multiple = "error"` (`guardMultiple`) | matches of one row | `tests/testthat/test-proof-golden-steps.R`: `join_error` and `join_right_error` with rows of 0, 1 and 2 matches (`specials`, `duplicates`), the error expected as `zutable_multiple_error` locally and on DuckDB |
| `proof_check()`'s time limit (`timeout`, 120 by default; D26) | wall-clock seconds per proof or test run | `tests/testthat/test-proof-toolchain.R`: `lake_run()` on a stand-in `lake` that sleeps 1 s and 6 s around a 3 s limit (a wall clock is not straddled at ±1 s on a shared runner, where a Windows shell takes a second to start): status and output kept below it; above it status 124, `timed_out`, output up to the limit kept, stopped before 6 s, and the stand-in's child stopped with it (its marker never written); a `lake` that exits 124 at once not read as stopped; 0 and `Inf` no limit; on Linux, macOS and Windows. `proof_check()` with a scripted `lake` (not Windows): a proof, a test, the `Claims` build and a `Diff` build stopped at a 2 s limit, the dependencies' build at 3 s not; with real Lean, an exact-reading proof stopped at 5 s and the claim then found false by its test |
| `int32` range | integer value | `tests/testthat/test-proof-golden-vocab.R` ("int32 overflow errors at +-2147483647 +- 1"): `+`, `-`, `*` and `date - date` at `limit - 1`, `limit`, `limit + 1` at both ends, in the model and the local executor; `round(x, -1)` at the largest multiple of ten in the range (a tie, to even) and the next past it, at both ends, in the model and the local executor; `cast()` from text at `limit` and `limit + 1` at both ends; `cast()` from `float64` at `limit` and `limit + 1` at both ends in `test-proof-golden-float64.R`; DuckDB on the same cases in `test-proof-golden-duckdb.R` |
| `date` range (`ZuProof.dateMin`, `dateMax`, ±2147483646 days; D38, zutable D66) | days since 1970-01-01 | `tests/testthat/test-proof-golden-vocab.R` ("a date leaves zutable's range at +-(2^31 - 2) days"): `date + int32`, `int32 + date` and `date - int32` at `limit - 1`, `limit` and `limit + 1` at both ends; `date_trunc()` of a year, quarter, month and week at the first day of the earliest whole one and the day before; `year()`, `month()`, `day()`, `cast(d, string)` and `date_trunc()` at both limits; in the model and the local executor, and on DuckDB in `test-proof-golden-duckdb.R`. `tests/testthat/test-proof-translate.R`: a date constant at ±2147483646 written, at ±2147483647 refused. `tests/testthat/test-proof-lean-as.R` ("the differential test's dates are the dates zutable holds"): both limits among the differential inputs, none past them, and a date function tested through `zutable` on all 10000 |
| int32 constant in a plan (`lean_value()`, ±2147483647) | integer value | `tests/testthat/test-proof-translate.R` ("int32, bool and date values are written exactly"): 2147483646, 2147483647, -2147483646 and -2147483647 written, 2147483648 and -2147483648 refused (`zutable_proof_plan_error`) |
| a query name with hand proofs (`hand_name_max`, 236 bytes: Lake's `<name>.olean.private.hash` within a 255-byte file name) | bytes of the query's name | `tests/testthat/test-proof-proofs.R` ("a name too long for Lake's build files of its module is not plain"): `hand_plain()` at 235 and 236 and not at 237, 250, 251; no alias written at 237, 250, 251, one at 236; with real Lean ("a query name at Lake's limit has hand proofs..."), a hand proof proven at 236 (on Windows, where a whole path has at most 260 characters, proven or broken), none read at 237, and a 251-character name checked |
| `proof_check()`'s `tests` (1 to `.Machine$integer.max`) and `seed` (0 to `.Machine$integer.max`) | random tables per claim; seed value | `tests/testthat/test-proof-claims.R`: `check_whole()` at 0, 1, 2 and at `.Machine$integer.max` - 1, itself and + 1; `proof_check()` refuses `tests = 0`, `-1` and `.Machine$integer.max + 1` and `seed = -1` (`zutable_proof_type_error`), and takes `tests = 1`, `seed = 0` and both at `.Machine$integer.max` (stopping only at the missing toolchain) |
| the input an R error of the differential test is reported on (`diff_check()`, the first 100 inputs searched one by one) | inputs | `tests/testthat/test-proof-lean-as.R` ("an R error is reported on its input among the first 100, past them on none"): a function that fails on input 99, 100 or 101 alone, of 150; the error names the input for 99 and 100 and none for 101, and is a `zutable_proof_translation_error` in all three |
<!-- markdownlint-enable MD013 -->
