# The Lean source of a query

`lean_source()` translates a `zutable` query into Lean 4, the definition
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
checks claims about. It builds the query's plan from the schemas of its
inputs alone, with
[`zt_plan()`](https://pedrobtz.github.io/zutable/reference/zt_plan.md),
before any data exists, and writes one function of the Lean model per
plan step and one definition of the model's vocabulary, `ZuProof.Zt`,
per vocabulary call. It needs no Lean toolchain.

## Usage

``` r
lean_source(q, schema)
```

## Arguments

- q:

  The query: a function of its input tables, made of `zutable` brackets,
  as
  [`zt_plan()`](https://pedrobtz.github.io/zutable/reference/zt_plan.md)
  takes it.

- schema:

  The schema of the query's input, from
  [`schema()`](https://pedrobtz.github.io/zutable/reference/schema.md),
  or a list of schemas named by the query's arguments.

## Value

The Lean file, a string of class `zutable_proof_lean_source` that prints
as the file. It is UTF-8: write it with
`writeLines(x, path, useBytes = TRUE)`.

## The Lean file

The file imports `ZuProof`, the Lean model of `zutable`, and declares,
in a namespace named after the query:

- `Row1`, `Row2`, ...: one structure per row type, named by the plan
  node that makes it (its position in
  [`zt_plan()`](https://pedrobtz.github.io/zutable/reference/zt_plan.md)'s
  `nodes`), with one `Option` field per column, `none` for `NA`;

- `step2`, `step3`, ...: one definition per plan step;

- `query`: the query's exact result, its steps in order, which claims
  are stated about;

- `run`: the query as `zutable` runs it, with no result where `zutable`
  raises a value error (an `int32` result out of range, a
  [`cast()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  that cannot represent its value).

The namespace is the query's own: a query named after a namespace Lean
already declares names in, such as `Id`, `StateT`, `Task`, `Nat` or
`Lean`, is refused with an error of class
`zutable_proof_unsupported_error`, here and by
[`proof_claim()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md),
[`proof_assume()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md),
[`proof_same()`](https://pedrobtz.github.io/zutable/reference/proof_same.md)
and
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md).

A query whose steps compute or carry a `float64` has a second reading,
in the namespace `Exact`: the same structures, steps and `query` with
`float64` read as exact rationals (`Rat`), and beside it `exactRow1`,
..., which read an input row exactly through the axiom
`ZuProof.float64_exact`. It is what
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
proves claims about `float64` values on. It has no
[`sqrt()`](https://rdrr.io/r/base/MathFun.html),
[`exp()`](https://rdrr.io/r/base/Log.html),
[`log()`](https://rdrr.io/r/base/Log.html) or `^`, and no constant that
is not finite: a query with one has no exact reading, and a comment in
the file says why.

## r() nodes

An [`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
node calls R code, read as
[`lean_as()`](https://pedrobtz.github.io/zutable/reference/lean_as.md)
describes: a function
[`lean_as()`](https://pedrobtz.github.io/zutable/reference/lean_as.md)
translates is its Lean definition (the file then needs the modules that
define it, which
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
imports); a function whose body is one expression of `zutable`'s
vocabulary is that expression; any other is an `axiom`, a function of
the whole columns the node reads (and of the group's key, inside an
aggregate), one per call, and the namespace is `noncomputable`. Names
are looked up in the query's environment.

## What is translated

The steps `where` (a filter), `select` (a projection) and `select` with
aggregates, `by` and `having`, `distinct`, `order` (a stable sort, `NA`
last), `limit`, and
[`zutable::join()`](https://pedrobtz.github.io/zutable/reference/join.md)
(inner, left, right, full, semi and anti, with each `multiple` and
`na_equal`), over columns of type `bool`, `int32`, `string`, `date` and
`float64`, grouping, sorting and joining by any of them, and every
vocabulary function on those types. A join with `multiple = "error"` has
no result in `run` where a row has several matches, as `zutable` raises
`zutable_multiple_error` there. The rest is refused with an error of
class `zutable_proof_unsupported_error`, which names what was refused: a
window (`over()`), an
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md) node
not translated where no column holds it (a `by` key, a `having`, a sort
key), a column of another type,
[`cast()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
of a `float64` to `string` (`zutable` writes a double's shortest digits,
which the model does not), a `date_trunc()` unit other than `"year"`,
`"quarter"`, `"month"`, `"week"` and `"day"`, and `upper()` or `lower()`
of a constant that is not ASCII, which `zutable` maps as the platform
does. A plan of a version zutable does not know is refused with class
`zutable_proof_plan_error`. Errors in the query itself are `zutable`'s
own, raised by
[`zt_plan()`](https://pedrobtz.github.io/zutable/reference/zt_plan.md).

Where `zutable` follows the platform, the Lean source leaves the value
unknown to a proof, as an `opaque` function whose code is one way to
compute it: [`sum()`](https://rdrr.io/r/base/sum.html) and
[`mean()`](https://rdrr.io/r/base/mean.html) of numbers, which R adds in
`long double` where it has one, and `upper()` and `lower()` of a
character beyond ASCII, which follow the locale.

## See also

[`zt_plan()`](https://pedrobtz.github.io/zutable/reference/zt_plan.md)
for the plan it translates.

## Examples

``` r
library(zutable)
by_desk <- function(positions) {
  positions[pnl > 0L, .(total = sum(pnl), n = count()), by = desk]
}
lean_source(by_desk, schema(desk = string, pnl = int32))
#> -- Generated by zutable from the plan of `by_desk`. Do not edit.
#> import ZuProof
#> 
#> set_option linter.unusedVariables false
#> 
#> namespace by_desk
#> 
#> /-- Node 1: a row of the input `positions`. -/
#> structure Row1 where
#>   mk ::
#>   desk : Option String
#>   pnl : Option Int
#>   deriving Repr, BEq
#> 
#> instance : ZuProof.Row Row1 where
#>   columns := [
#>     { name := "desk", ty := .string, nullable := true },
#>     { name := "pnl", ty := .int32, nullable := true }]
#>   cells r := [.string r.desk, .int32 r.pnl]
#>   ofCells
#>     | [.string c1, .int32 c2] => some (Row1.mk c1 c2)
#>     | _ => none
#> 
#> /-- Node 3: a row of a `select` with aggregates, one per group. -/
#> structure Row3 where
#>   mk ::
#>   desk : Option String
#>   total : Option Float
#>   n : Option Int
#>   deriving Repr, BEq
#> 
#> instance : ZuProof.Row Row3 where
#>   columns := [
#>     { name := "desk", ty := .string, nullable := true },
#>     { name := "total", ty := .float64, nullable := true },
#>     { name := "n", ty := .int32, nullable := false }]
#>   cells r := [.string r.desk, .float64 r.total, .int32 r.n]
#>   ofCells
#>     | [.string c1, .float64 c2, .int32 c3] => some (Row3.mk c1 c2 c3)
#>     | _ => none
#> 
#> /-- Node 2: `where`, the rows whose predicate is TRUE. -/
#> @[zuproof] def step2 (t : ZuProof.Table Row1) : ZuProof.Table Row1 :=
#>   ZuProof.filter (fun (r : Row1) => (ZuProof.Zt.gt r.pnl (some 0 : Option Int))) t
#> 
#> /-- Node 3: `select` with aggregates, `by`: one row per group. -/
#> @[zuproof] def step3 (t : ZuProof.Table Row1) : ZuProof.Table Row3 :=
#>   ZuProof.aggregate
#>     (fun (r : Row1) => r.desk)
#>     (fun (k : (Option String)) (grp : List Row1) => ({
#>       desk := k,
#>       total := ((ZuProof.Zt.sumInt32 (grp.map fun (r : Row1) => r.pnl)) : Option Float),
#>       n := (ZuProof.Zt.count grp)
#>     } : Row3))
#>     t
#> 
#> /-- The query's exact result: its steps in order. -/
#> def query (t1 : ZuProof.Table Row1) : ZuProof.Table Row3 :=
#>   let t2 := step2 t1
#>   let t3 := step3 t2
#>   t3
#> 
#> /-- The query as zutable runs it: no result where a check of one of its
#> steps fails, as zutable raises a value error there. -/
#> def run (t1 : ZuProof.Table Row1) : Except ZuProof.Failure (ZuProof.Table Row3) := do
#>   let t2 := step2 t1
#>   let t3 := step3 t2
#>   pure t3
#> 
#> -- The exact reading (design D13, D16): the query over Rat, float64 read
#> -- as exact rationals, with no rounding, NaN or infinities.
#> namespace Exact
#> noncomputable section
#> 
#> /-- Node 1: a row of the input `positions`. -/
#> structure Row1 where
#>   mk ::
#>   desk : Option String
#>   pnl : Option Int
#>   deriving Repr, BEq
#> 
#> /-- Node 3: a row of a `select` with aggregates, one per group. -/
#> structure Row3 where
#>   mk ::
#>   desk : Option String
#>   total : Option Rat
#>   n : Option Int
#>   deriving Repr, BEq
#> 
#> /-- Node 2: `where`, the rows whose predicate is TRUE. -/
#> @[zuproof] def step2 (t : ZuProof.Table Row1) : ZuProof.Table Row1 :=
#>   ZuProof.filter (fun (r : Row1) => (ZuProof.Zt.gt r.pnl (some 0 : Option Int))) t
#> 
#> /-- Node 3: `select` with aggregates, `by`: one row per group. -/
#> @[zuproof] def step3 (t : ZuProof.Table Row1) : ZuProof.Table Row3 :=
#>   ZuProof.aggregate
#>     (fun (r : Row1) => r.desk)
#>     (fun (k : (Option String)) (grp : List Row1) => ({
#>       desk := k,
#>       total := ((ZuProof.Zt.sumInt32 (grp.map fun (r : Row1) => r.pnl)) : Option Rat),
#>       n := (ZuProof.Zt.count grp)
#>     } : Row3))
#>     t
#> 
#> /-- The query's exact result: its steps in order. -/
#> def query (t1 : ZuProof.Table Row1) : ZuProof.Table Row3 :=
#>   let t2 := step2 t1
#>   let t3 := step3 t2
#>   t3
#> 
#> end
#> 
#> end Exact
#> 
#> /-- A row of `Row1` read exactly: each float64 through float64_exact. -/
#> noncomputable def exactRow1 (r : Row1) : Exact.Row1 :=
#>   Exact.Row1.mk r.desk r.pnl
#> 
#> end by_desk
```
