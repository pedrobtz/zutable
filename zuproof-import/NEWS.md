# zuproof 0.0.0.9000

* Package skeleton: the identity, the `zutable` dependency and the CI wiring.
* `lean_source()` translates a `zutable` query into Lean 4, from the plan
  `zutable::zt_plan()` builds from the input's schema: one row structure
  per step's result, one function of zuproof's Lean model per `where`,
  `select` and aggregating `select` (with `by` and `having`), and one
  definition per vocabulary call. It needs no Lean toolchain. Steps and
  expressions the model does not have yet are refused with a
  `zuproof_unsupported_error` naming them (#5).
