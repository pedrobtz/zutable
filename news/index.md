# Changelog

## zutable 0.2.0

zuproof 0.1.0 has merged into zutable
([\#141](https://github.com/pedrobtz/zutable/issues/141)): a query’s
plan can now be translated into Lean 4, where the properties you claim
of its result are proven automatically, tested on random tables with
Plausible, or proven by hand.
[`vignette("proofs")`](https://pedrobtz.github.io/zutable/articles/proofs.md)
shows how.

### Breaking changes

These concern code written for zuproof 0.1.0; nothing of zutable 0.1.0
changes.

- zuproof’s `claim()`, `assume()`, `check()`, `same()` and
  `same_total()` are
  [`proof_claim()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md),
  [`proof_assume()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md),
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md),
  [`proof_same()`](https://pedrobtz.github.io/zutable/reference/proof_same.md)
  and
  [`proof_same_total()`](https://pedrobtz.github.io/zutable/reference/proof_same.md),
  with no deprecation
  ([\#142](https://github.com/pedrobtz/zutable/issues/142)).
  [`lean_source()`](https://pedrobtz.github.io/zutable/reference/lean_source.md),
  [`lean_as()`](https://pedrobtz.github.io/zutable/reference/lean_as.md),
  [`install_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md)
  and
  [`uninstall_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md)
  keep their names.
- Errors are `zutable_proof_<kind>_error`, then `zutable_proof_error`
  and `zutable_error`, where zuproof’s were `zuproof_<kind>_error` and
  `zuproof_error`. The S3 classes are `zutable_proof_claim`,
  `zutable_proof_report`, `zutable_proof_lean_source` and
  `zutable_proof_lean_as`
  ([\#142](https://github.com/pedrobtz/zutable/issues/142)).
- The options `zuproof.elan_home` and `zuproof.lean_path` are
  `zutable.elan_home` and `zutable.lean_path`, and the environment
  variables `ZUPROOF_ELAN_HOME`, `ZUPROOF_LEAN_PATH` and
  `ZUPROOF_LEAN_REQUIRED` are `ZUTABLE_ELAN_HOME`, `ZUTABLE_LEAN_PATH`
  and `ZUTABLE_LEAN_REQUIRED`
  ([\#142](https://github.com/pedrobtz/zutable/issues/142)).
- The cache, where
  [`install_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md)
  puts elan and
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  builds its Lean projects, is `proof` under
  `tools::R_user_dir("zutable", "cache")`. An elan that zuproof’s
  [`install_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md)
  installed is not found there: install it again with
  [`install_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md),
  and remove the old one, with zuproof’s projects, by deleting
  `tools::R_user_dir("zuproof", "cache")`
  ([\#142](https://github.com/pedrobtz/zutable/issues/142)).
- [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  fetches `ZuProof`, the Lean model, from the `lean` directory of
  zutable’s GitHub repository (<https://github.com/pedrobtz/zutable>),
  at the commit this version pins, not from zuproof’s repository. A copy
  named by `zutable.lean_path` or `ZUTABLE_LEAN_PATH` is a copy of that
  directory ([\#180](https://github.com/pedrobtz/zutable/issues/180)).

### New features

#### Translating queries

- [`lean_source()`](https://pedrobtz.github.io/zutable/reference/lean_source.md)
  writes the Lean source of a `zutable` query, from the plan
  [`zt_plan()`](https://pedrobtz.github.io/zutable/reference/zt_plan.md)
  builds for the input’s schema. It needs no Lean toolchain. The model
  covers `where`, `select`, aggregating `select` (with `by` and
  `having`), `distinct`, `order`, `limit` and
  [`join()`](https://pedrobtz.github.io/zutable/reference/join.md)
  (inner, left, right, full, semi and anti, with `multiple` and
  `na_equal`), on `bool`, `int32`, `float64`, `string` and `date`
  columns and the whole of `zutable`’s vocabulary on them. A date is one
  `zutable` holds, within 2^31 - 2 days of 1970-01-01: date arithmetic
  and `date_trunc()` that leave that range are a value error, as `int32`
  overflow is. Each step and function is checked against both of
  `zutable`’s executors, local and DuckDB, on golden tables. Steps the
  model does not have are refused with a
  `zutable_proof_unsupported_error`, and so is a query named after a
  namespace Lean already has (`Id`, `StateT`, `Task`, …), which would
  not compile.
- Where `zutable` follows the platform, the model leaves the value
  unknown, so a proof holds on every platform:
  [`sum()`](https://rdrr.io/r/base/sum.html) and
  [`mean()`](https://rdrr.io/r/base/mean.html) of numbers, which R adds
  in `long double` where it has one, and `upper()` and `lower()` of
  characters beyond ASCII, which follow the locale.
- [`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  nodes, which call R code, are by default an axiom, a function of the
  columns they read: each call its own, and inside an aggregate a
  function of the group’s key too, so two calls of the same code need
  not agree. A function whose body is one expression of `zutable`’s
  vocabulary is translated as that expression, and
  `lean_as(f, "Risk.loss", type = ...)` says that an R function computes
  a definition in your own Lean modules. Either translation is tested
  against R on 10000 inputs, edge cases first, before any proof; a
  difference stops
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  with a `zutable_proof_translation_error`. Where an
  [`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  node’s R code raises an error, or returns a column of the wrong
  length, `zutable` gives no result, and
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  counts that input as it counts a value error, keeping R’s first error
  in the report instead of stopping.

#### Claims

- [`proof_claim()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md)
  states a property of a query’s result: `all(p)`, `any(p)`,
  `!anyDuplicated(k)` or `all_unique(k1, k2, ...)`, meaning
  [`isTRUE()`](https://rdrr.io/r/base/Logic.html) of it.
  [`proof_assume()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md)
  states one of its input, which every claim takes as a hypothesis; it
  is for a query of one input table, and refuses one of several when
  called, with a `zutable_proof_unsupported_error`. Other forms are
  refused with a `zutable_proof_claim_error`.
- A bare name in a claim is a column of the result (of the input, in
  [`proof_assume()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md)),
  and any other is refused with a `zutable_proof_claim_error`. A
  variable of your session is written `..x`, as in `zutable`:
  [`proof_claim()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md)
  reads it when called, and the report prints its value.
- `proof_same(q1, q2)` claims that `q2` gives a result wherever `q1`
  does, with the same rows in the same order, compared as
  [`identical()`](https://rdrr.io/r/base/identical.html) compares them;
  `proof_same_total(q1, q2, col)` that it gives the same total of `col`.
  An input on which `q2` raises an error and `q1` does not makes the
  claim false. Equivalence is the claim both ways.

#### Checking

- [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  writes a Lake project in zutable’s cache directory and checks each
  claim there: proven by an automatic tactic script, tested on random
  tables with Plausible, or false, with the counterexample as a data
  frame replayed through `zutable`. A tested claim is never reported as
  proven.
- The report lists the axioms each proof rests on, as Lean’s kernel
  collects them. A proof counts only on Lean’s own axioms,
  `ZuProof.float64_exact` and the query’s own: one that rests on
  `sorry`, `native_decide` or an `axiom` of yours is not proven, and the
  report names the axiom. A claim about `float64` values is proven over
  exact rationals under the named axiom `ZuProof.float64_exact`; one
  that needs [`sqrt()`](https://rdrr.io/r/base/MathFun.html),
  [`exp()`](https://rdrr.io/r/base/Log.html),
  [`log()`](https://rdrr.io/r/base/Log.html) or `^` is tested instead,
  on tables with `NaN`, both infinities and `-0`. A claim proven on the
  exact rationals is tested too: when `zutable` confirms a
  counterexample, it is `false`, “proven on the exact reading only”.
- A query that calls [`sum()`](https://rdrr.io/r/base/sum.html) or
  [`mean()`](https://rdrr.io/r/base/mean.html) of numbers, or R code
  through an
  [`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  axiom, is tested in `zutable` on the random tables, not in Lean.
- A claim can be proven by hand: `proof_check(lean = )` reads the
  theorem `Proof.«description»` from `Proofs/<q>.lean` in your
  directory, writing nothing there. A proof Lean no longer accepts,
  because the query or an assumption changed, is reported `broken`, and
  the claim is tested instead. Proofs by hand are for a query whose name
  is a plain Lean identifier of at most 236 characters;
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  checks a query of a longer name too, without them.
- Your Lean modules are input
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  does not trust. What a proof proves and the axioms it rests on come
  from Lean’s kernel, through an executable of the Lean model’s package
  that runs none of their code, never from a message a Lean file prints;
  and before a proof that rests on your modules counts, Lean’s kernel
  checks them again (`leanchecker`). The query and its claims import
  your modules only for a
  [`lean_as()`](https://pedrobtz.github.io/zutable/reference/lean_as.md)
  node.
- `proof_check(timeout = )` limits each proof and each test, in seconds.
  A proof stopped there is not proven and the claim is tested; a test
  stopped there gives `unknown`.
- The first
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  fetches `ZuProof`, the Lean model, and with it Plausible, so it needs
  the network once.

#### Lean toolchain

- A Lean toolchain is optional: without one,
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  stops with a `zutable_proof_toolchain_error` and
  [`lean_source()`](https://pedrobtz.github.io/zutable/reference/lean_source.md)
  still works.
- [`install_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md)
  installs a pinned elan release, checked against its SHA-256, and the
  Lean release the model needs into zutable’s cache directory, without
  changing the `PATH`;
  [`uninstall_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md)
  removes it. Nothing installs unless you call it.

### Other changes

- The help of
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md),
  [`install_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md)
  and
  [`lean_source()`](https://pedrobtz.github.io/zutable/reference/lean_source.md)
  names zutable’s repository and cache, where it still named zuproof’s
  ([\#179](https://github.com/pedrobtz/zutable/issues/179)).
- The proof tests and goldens run with the rest of the suite. The DuckDB
  goldens are an oracle for zutable’s SQL emitter, and fail rather than
  skip when it is missing
  ([\#181](https://github.com/pedrobtz/zutable/issues/181)). The Lean
  tests run shuffled with their seed printed
  ([\#166](https://github.com/pedrobtz/zutable/issues/166)), and the
  platform legs hand them the elan
  [`install_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md)
  installed ([\#178](https://github.com/pedrobtz/zutable/issues/178)).

## zutable 0.1.0

- Initial release, on r-universe.
- A `float64` constant in DuckDB SQL is written with all 17 significant
  digits on Windows arm64 too, where R’s
  [`sprintf()`](https://rdrr.io/r/base/sprintf.html) lost those past
  about the 16th (`0.1` became `CAST(0.1 AS DOUBLE)`, `2^53 - 1` read
  back as `2^53`); the SQL’s other numbers are written the same way
  ([\#137](https://github.com/pedrobtz/zutable/issues/137)).
- [`abs()`](https://rdrr.io/r/base/MathFun.html) of an `int32` is its
  absolute value; it returned its argument
  ([\#117](https://github.com/pedrobtz/zutable/issues/117)).
  `round(x, digits)` of an `int32` rounds to a multiple of `10^-digits`,
  half to even, gives `NA` for a missing `digits`, and is an overflow
  error past the `int32` range; it ignored `digits`
  ([\#118](https://github.com/pedrobtz/zutable/issues/118)).
- An aggregate of a constant is computed over the group’s rows, as SQL
  does, so `sum(1L)` is the group’s row count; it was folded to the
  constant when the query was planned
  ([\#126](https://github.com/pedrobtz/zutable/issues/126)).
- `cast(b, string)` of a `bool` column with no `TRUE` or `FALSE` gives a
  character vector
  ([\#119](https://github.com/pedrobtz/zutable/issues/119)), and
  `cast(s, timestamp)` of a column with no values no longer fails.
  [`cast()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  from text to a `timestamp("s")` or `timestamp("ms")` refuses a finer
  part, as from a timestamp.
- `upper()`, `lower()`, `trim()` and `cast(, bool)` take text holding
  the noncharacters U+FFFE and U+FFFF, which have no case; they raised a
  bare `simpleError`
  ([\#129](https://github.com/pedrobtz/zutable/issues/129)).
- The DuckDB emitter refuses what the local executor refuses: an `int32`
  result of -2^31 (R’s `NA`) from `+`, `-`, `*`,
  [`round()`](https://rdrr.io/r/base/Round.html) and `date - date`
  ([\#120](https://github.com/pedrobtz/zutable/issues/120)); text
  [`cast()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  cannot read ([\#121](https://github.com/pedrobtz/zutable/issues/121)),
  a `float64` that is not a whole `int32`
  ([\#127](https://github.com/pedrobtz/zutable/issues/127)), and a date
  or timestamp out of a timestamp’s range or finer than its unit.
  `cast(d, string)` writes years outside 0000 to 9999 as the local
  executor does
  ([\#132](https://github.com/pedrobtz/zutable/issues/132)).
- [`sum()`](https://rdrr.io/r/base/sum.html) and
  [`mean()`](https://rdrr.io/r/base/mean.html) of a `float64` are R’s,
  which add in `long double` where the platform has one, so their last
  bits can differ between platforms and engines
  ([\#131](https://github.com/pedrobtz/zutable/issues/131)).
- A date is whole days within 2^31 - 2 of 1970-01-01, DuckDB’s finite
  `DATE`. An infinite date, or one beyond that, is a
  `zutable_value_error` on entry, from
  [`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  and as a caller’s constant, and so is `date + int32`, `date - int32`
  or `date_trunc()` whose result leaves the range, in both executors.
  `date_trunc()` of a date is emitted in DuckDB’s date functions, so it
  no longer fails there for dates beyond its `TIMESTAMP` range
  ([\#128](https://github.com/pedrobtz/zutable/issues/128)).
- `upper()` and `lower()` map ASCII letters by their own table, whatever
  the locale, so `upper("i")` is `"I"` under `tr_TR.UTF-8` too
  ([\#130](https://github.com/pedrobtz/zutable/issues/130)).
- [`zt_plan()`](https://pedrobtz.github.io/zutable/reference/zt_plan.md)
  returns the typed plan of a query, a function of its input tables,
  built from their schemas alone, as a documented list with a version
  ([\#116](https://github.com/pedrobtz/zutable/issues/116)).
- In `having`, an aggregate’s arguments read the group’s input rows and
  a name outside an aggregate reads the result, in both executors; an
  aggregate over a column only the result has is an error. An aggregate
  of a caller’s constant counts the group’s rows in the reference
  executor too ([\#123](https://github.com/pedrobtz/zutable/issues/123),
  [\#124](https://github.com/pedrobtz/zutable/issues/124)).
