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
