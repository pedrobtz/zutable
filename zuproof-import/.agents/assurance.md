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
| Lean model vs `zutable` local executor: every other `zt_vocab` entry on `bool`, `int32`, `string`, `date` | reference implementation: golden rows from the model, row for row | gap #4 |
| Lean model vs `zutable` DuckDB emitter | reference implementation: the same goldens through `zutable`'s SQL emitter | gap #4 |
| plan to Lean source | bytes the other side received: Lean compiles it and evaluates it to `zutable`'s result | gap #5 |
| claim to Lean theorem | round trip: a counterexample, run through `zutable`, violates the claim | gap #6 |
| `#print axioms` output to the report | fixture proofs whose axiom sets are known, as Lean prints them | gap #7 |
| R function vs `lean_as()` definition | equivalent inputs compared: R function and Lean definition on random inputs | gap #7 |
<!-- markdownlint-enable MD013 -->

## Limits

One row per limit the package enforces. "Straddled by" is the test of
`limit - 1`, `limit` and `limit + 1` on every path that reaches it.

| Limit | Unit | Straddled by |
| --- | --- | --- |
| `int32` range | integer value | gap #4 |
