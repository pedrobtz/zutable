# zuproof 0.0.0.9000

* Package skeleton: the identity, the `zutable` dependency and the CI wiring.
* `lean_source()` translates a `zutable` query into Lean 4, from the plan
  `zutable::zt_plan()` builds from the input's schema: one row structure
  per step's result, one function of zuproof's Lean model per `where`,
  `select` and aggregating `select` (with `by` and `having`), and one
  definition per vocabulary call. It needs no Lean toolchain. Steps and
  expressions the model does not have yet are refused with a
  `zuproof_unsupported_error` naming them (#5).
* `claim()` states a property of a query's result, in one of the forms
  `all(p)`, `any(p)`, `!anyDuplicated(k)` and `all_unique(k1, k2, ...)`,
  meaning `isTRUE()` of it; `assume()` states one of its input, which every
  claim takes as a hypothesis. Other forms, and aggregates inside them, are
  refused with a `zuproof_claim_error` (#6).
* `check()` writes a Lake project in zuproof's cache directory and checks
  each claim there: proven by an automatic tactic script, tested on random
  tables with Plausible, or false, with the counterexample as a data frame,
  replayed through `zutable`. A tested claim is never reported as proven.
  Without a Lean toolchain it stops with a `zuproof_toolchain_error` (#6).
* `install_elan()` installs a pinned elan release, checked against its
  SHA-256, and the Lean toolchain zuproof needs into zuproof's cache
  directory, without changing the `PATH`; `uninstall_elan()` removes it.
  Nothing installs unless you call it (#6).
* `float64` is in the model (#7): its whole vocabulary, the mixed `int32`
  and `float64` signatures and grouping by a `float64`, with `zutable`'s
  rules for `NaN` (a value, equal to itself, above every number), `-0`
  and R's rounding, checked against `zutable` on golden tables. `check()`
  tries a claim on Lean's `Float` first, where a claim that does not look
  at values (one row per key) needs no axiom, then on the query's exact
  reading over rationals, its inputs read through the axiom
  `ZuProof.float64_exact`. A claim whose exact reading needs `sqrt()`,
  `exp()`, `log()` or `^` is not proven, the report says why, and it is
  tested, now on random tables with `NaN`, both infinities, `-0` and large
  values. `cast()` of a `float64` to `string` is refused.
* The report lists the axioms each proof rests on, as Lean's
  `#print axioms` prints them, beyond Lean's own `propext`,
  `Classical.choice` and `Quot.sound`, so `sorryAx` would show;
  `ZuProof.float64_exact` is printed with what it means (#7).
* `r()` nodes, which call R code, are translated (#20). By default a node
  is an axiom, a function of the whole columns it reads (of the group's
  rows inside an aggregate), as `zutable` runs it: a claim that does not
  depend on its values (one row per key) is proven, the report naming the
  axiom, and the others are tested in `zutable` itself on random tables.
  A function whose body is one expression of `zutable`'s vocabulary is
  translated as that expression. `lean_as(f, "Risk.loss", type = ...)`
  says that an R function computes a Lean definition, which
  `check(lean = )` reads from a directory of the user's Lean modules,
  writing nothing there. Either translation is tested before any proof:
  on 10000 inputs (an edge grid with `NA`, `NaN`, both infinities, `-0`,
  the `int32` limits, subnormals and text beyond ASCII, then random
  bits), R through `zutable`'s own `r()` against Lean, bit for bit, and
  on the inputs reversed. A difference stops `check()` with a
  `zuproof_translation_error` naming the input and both outputs. A claim
  calling `r()` is refused.
* `distinct`, `order`, `limit` and `zutable::join()` are in the model and
  the translator (#8): `distinct` keeps each row's first occurrence,
  comparing a `float64` as `zutable` does (`NaN` with `NaN`, `-0` with
  `0`); `order` is stable, `NA` last either way, `NaN` above every
  number, and may read a column the `select` leaves out; `limit` takes a
  whole number of rows, or `Inf`; joins are inner, left, right, full, semi
  and anti, with `multiple` (`"all"`, `"first"`, `"last"`, `"error"`,
  which stops `run` as `zutable_multiple_error` stops `zutable`) and
  `na_equal`. Each is checked against both of `zutable`'s executors on
  golden tables with ties, duplicate keys, `NA`, `NaN` and `-0`. Claims
  about their results are proven by the automatic script with new model
  lemmas, and a counterexample of a query of two tables replays through
  `zutable` on both.
* `same(q1, q2)` claims that two queries give the same rows, in order, for
  every input, compared as `identical()` compares them; `same_total(q1,
  q2, col)` that they give the same total of `col`. Both are claims about
  `q1`, which `check(q1, schema)` proves, tests, or finds false with a
  counterexample on which `zutable` gives the two queries different rows
  (#8). Queries with different columns, or an `r()` node, are refused.
* `same(q1, q2)` now means that `q2` gives a result wherever `q1` does,
  with the same rows; where `q1` raises an error nothing is claimed. An
  input on which `q2` raises an error and `q1` does not, such as an
  `int32` overflow the rewrite introduces or a join with `multiple =
  "error"` on a second match, makes the claim false, and the report
  replays it through `zutable`, printing the error. Equivalence is the
  claim both ways. `same_total()` follows the same rule (#26).
* A counterexample whose replay raises `zutable_multiple_error` is read
  as `zutable` giving no result, as a `zutable_value_error` is, instead of
  stopping `check()` (#26).
* `check(timeout = 120)` limits each proof and each test to that many
  seconds. A proof stopped there is not proven, the report says "stopped
  after 120 s", and the claim is tested; a test stopped there gives
  `unknown`; a build every claim needs stopped there stops `check()` with
  a `zuproof_lean_error`. The first build of Lean's libraries, which can
  take minutes, is not limited (#22).
* A claim can be proven by hand, in Lean (#9). `check()` states each claim
  about `q` as `Claim.«description»`, in the Lean namespace named after
  `q`, and reads a proof by hand, the theorem `Proof.«description»`, from
  `Proofs/<q>.lean` in the directory given as `lean`, which imports
  `Checks.<q>`. A claim with a proof by hand is checked by it first: Lean
  checks the proof against the claim's statement as it is now, and the
  report says "proven by hand", with the axioms the proof rests on,
  `sorryAx` included. A proof Lean no longer accepts, because the query or
  an assumption changed, is reported `broken`, a fifth status, with what
  Lean said, and the claim is tested on random tables instead (`false`
  when they find a counterexample). `check()` writes nothing in `lean`,
  and `lean` may now hold only proofs. A query whose name is not a plain
  Lean identifier, such as `loss.by.desk`, has no proofs by hand.
* A claim's description names its statement in Lean, so `claim()` refuses
  one with a guillemet (`«`, `»`) or a control character, such as a
  newline, with a `zuproof_claim_error`; so do `same()` and `same_total()`
  for a second query whose name has one (#9).
* The Get started vignette follows design §1's risk query on `float64`
  columns, runs every chunk that needs no Lean toolchain, and shows a
  proof by hand (#9).
