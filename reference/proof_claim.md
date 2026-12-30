# State a property of a query

`proof_claim()` records a property of the result of the query `q`, which
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
states as a Lean theorem and tries to prove. `proof_assume()` records a
property of the query's input, which every claim about `q` takes as a
hypothesis.

## Usage

``` r
proof_claim(q, description, expr)

proof_assume(q, expr)
```

## Arguments

- q:

  The query: a function of its input tables, passed by its name, as
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  will be given it.

- description:

  What the claim says, in words: one string, which names the claim in
  the report, and its statement in Lean, `Claim.«description»`, which a
  proof by hand proves (see
  [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)).
  So it holds no guillemet (`«` or `»`) and no control character, such
  as a newline or a tab: one that does is refused with an error of class
  `zutable_proof_claim_error`.

- expr:

  The claim (for `proof_assume()`, the assumption): one of the forms
  above, not evaluated.

## Value

The recorded claim or assumption, invisibly.

## Details

Both are recorded under the name `q` is passed by, for the session:
`proof_check(q, ...)` reads the claims recorded under the same name. A
claim with the description of an earlier one about the same query
replaces it, and so does an assumption with the same expression, so a
script can be run again.

## Claim forms

A claim is one of these forms, whose arguments are `zutable` expressions
over the columns of the result (for `proof_assume()`, of the input),
typed and evaluated by `zutable` as a `select` would evaluate them:

- `all(p)`: `p` is `TRUE` on every row: not `FALSE`, and not `NA`;

- `any(p)`: `p` is `TRUE` on at least one row;

- `!anyDuplicated(k)`: no two rows have the same key `k`, `NA` equal to
  `NA`, as base R counts duplicates;

- `all_unique(k1, k2, ...)`: no two rows have the same keys.

A claim means [`isTRUE()`](https://rdrr.io/r/base/Logic.html) of the
form on the result, with base R's
[`all()`](https://rdrr.io/r/base/all.html),
[`any()`](https://rdrr.io/r/base/any.html) and
[`anyDuplicated()`](https://rdrr.io/r/base/duplicated.html), not
`zutable`'s aggregates, so it can also be evaluated on real data. A row
on which `zutable` would raise a value error evaluating an argument (an
`int32` out of range) makes the claim false. The Lean statement says
exactly that, for every input table of the schema
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
is given.

An assumption is about the input of a query of one input table:
`proof_assume()` on a query of several, such as a
[`join()`](https://pedrobtz.github.io/zutable/reference/join.md) of two
tables, is refused with an error of class
`zutable_proof_unsupported_error`.

## Names

A bare name in a claim is a column of the result (for `proof_assume()`,
of the input). A variable of your session is written `..x`, as in
`zutable`: `proof_claim()` and `proof_assume()` read `x` once, when they
are called, in the environment they are called from, and
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)'s
report prints its value under the claim. So a claim means the same in
every session, and a misspelled column is an error rather than a
variable. `Inf` and `NaN` are the numbers.

Refused, with an error of class `zutable_proof_claim_error`: any other
form, an aggregate ([`sum()`](https://rdrr.io/r/base/sum.html),
`count()`, ...) inside an argument,
[`anyDuplicated()`](https://rdrr.io/r/base/duplicated.html) with a
second argument, for which `all_unique()` is the form, a bare name that
is not a column (when
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
types the claim), and `..x` where there is no variable `x`.

## See also

[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md),
which checks the claims.

## Examples

``` r
library(zutable)
by_desk <- function(positions) {
  positions[pnl > 0L, .(total = sum(pnl), n = count()), by = desk]
}
proof_claim(by_desk, "one row per desk", !anyDuplicated(desk))
proof_claim(by_desk, "every desk has a position", all(n >= 1L))
proof_assume(by_desk, all(!is.na(desk)))
# A variable of the session, read now.
lo <- 0L
proof_claim(by_desk, "totals above the floor", all(total > ..lo))
```
