# RFC 0085: `zuproof`, zutable queries checked in Lean

Adopted from [RFC 0085](https://github.com/pedrobtz/packages/blob/7ffdac628a179b029bc0076c9dbadea2293ff05b/rfcs/not-started/0085-zulean-zutable-queries-checked-in-lean.md) on 2026-12-10. This file is the single source of truth for the design; the RFC is now a pointer here.
The RFC called the package `zulean`; it was renamed `zuproof` the same day
(D12).

- **Status:** Accepted 2026-12-10: the maintainer confirmed D1 to D11
  and decided Q1, Q5, Q6 and Q8 (D12 to D15). D16 to D24 were decided
  on 2026-12-11, when Stage 5 stopped before it was built
  ([#7](https://github.com/pedrobtz/zuproof/issues/7)), and D25 and D26
  the same day, after Stage 6
  ([#26](https://github.com/pedrobtz/zuproof/issues/26),
  [#22](https://github.com/pedrobtz/zuproof/issues/22)), and D27 the same
  day, when Stage 7 stopped before it was built
  ([#9](https://github.com/pedrobtz/zuproof/issues/9)), and D29 to D33
  the same day, in Stage 11's review
  ([#35](https://github.com/pedrobtz/zuproof/issues/35),
  [#42](https://github.com/pedrobtz/zuproof/issues/42),
  [#58](https://github.com/pedrobtz/zuproof/issues/58),
  [#61](https://github.com/pedrobtz/zuproof/issues/61),
  [#60](https://github.com/pedrobtz/zuproof/issues/60)). This RFC
  reverses the direction of RFC 0084 (`zulinq`): the query is written in
  R and checked in Lean, rather than written in Lean and run in R. D11
  records what that means for 0084.
- **Date:** 2026-12-10.
- **Packages:** `zuproof`. The name was free on CRAN, GitHub and
  r-universe on 2026-12-10. `Imports: zutable (>= 0.1.0)`.
  `Suggests: testthat (>= 3.2.0)`, and `duckdb` and `DBI` for the
  DuckDB oracle of §7 (2026-12-10, Stage 2). No `src/`. The Lean side is the
  package's own Lean library under `lean/`, on Lean core and Batteries;
  Mathlib is Q5. MIT.
- **Source:** `pedrobtz/zutable` at `0b43c1c` (2026-12-08) was read:
  `.agents/design.md` §1, §5, §7, §8, §14 and its decisions D22 and
  D44 to D49, `R/vocabulary.R` and `R/plan.R`. RFC 0084 was read as
  merged on `main` (`14c7512`). Prior art in §2 comes from web searches
  on 2026-12-09 and 2026-12-10. Nothing has been built, and no Lean code
  in this RFC has been compiled.

## 1. What zuproof is

`zuproof` translates a `zutable` query into Lean 4 and checks properties
of it there.

The R user writes the query as they would anyway, in `zutable`'s
bracket. `zutable` has already turned each bracket into a typed plan
over its closed vocabulary before reading any data. `zuproof` reads that
plan, writes a Lean definition that means the same thing under a Lean
model of `zutable`'s semantics, and states the properties the user
claims as Lean theorems. Lean then proves them, tests them on random
tables, or reports that neither could be done.

```r
library(zutable)

loss_by_desk <- function(positions) {
  positions[where  = desk != "XVA",
            select = .(loss = sum(ifelse(pnl_stress - pnl_base > 0,
                                         pnl_stress - pnl_base, 0))),
            by     = desk]
}

zuproof::claim(loss_by_desk, "loss is never negative",
              all(is.na(loss) | loss >= 0))
zuproof::claim(loss_by_desk, "one row per desk",
              !anyDuplicated(desk))

zuproof::check(loss_by_desk, schema = schema(positions))
#> loss_by_desk
#>   loss is never negative   proven
#>     axioms: ZuProof.float64_exact (float64 read as exact rationals:
#>             no rounding, NaN or infinities)
#>   one row per desk         proven
#>     axioms: none beyond Lean's own
```

`ifelse(d > 0, d, 0)` is `pmax(d, 0)`, which `zutable`'s vocabulary does
not have (D23). It matches `pmax()` on `NA` and `NaN`: in `zutable`,
`NA > 0` is `NA` and `NaN > 0` is `TRUE`.

### 1.1 What can be guaranteed

The guarantee is: **the property holds for every input table of the
given schema, under the Lean model of `zutable`.** Three things sit
outside it, and §6 treats each:

1. **The model.** If the Lean model of a plan step or vocabulary
   function differs from `zutable`'s executor, the proof is about the
   wrong program. The model is one shared piece, tested against
   `zutable`'s local executor and its DuckDB emitter on random tables
   (§7), and every user's proof relies on the same model.
2. **`float64`.** Lean's `Float` is IEEE arithmetic the kernel can
   compute, but proofs about its values are impractical. A property over
   `float64` columns is proven on `Float` when it does not look at the
   values, otherwise proven over exact rationals under an axiom the report
   names, `ZuProof.float64_exact`, which proves the formula and not the
   rounding (D8, D16), or tested.
3. **R functions the vocabulary does not cover.** An `r()` node is a
   function Lean knows nothing about until the user says something about
   it (§5.6), and what the user says is reported (§5.7).

### 1.2 Why this direction

Three ways to combine Lean and R data were considered while writing
RFC 0084 and this one:

| Option | Who writes Lean | What runs | Guarantee for the running code |
| --- | --- | --- | --- |
| Lean query, translated to R (0084) | every user | a translation | per query, by tests |
| LINQ-style verbs in R only | nobody | the R code | tests only |
| R query, translated to Lean (this RFC) | only for hard proofs | the R code | one shared model, tested once |

Writing in R and checking in Lean is the established pattern elsewhere:
Charon and Aeneas, and Hax, translate Rust into Lean, and
gnark-lean-extractor translates Go circuits into Lean, so that code
written in the everyday language is what gets checked. Its advantages
here:

- **The checked code is the running code.** There is no second version
  of the query to keep in step.
- **The translation starts from a plan, not from R source.** `zutable`
  has already resolved names, types and the vocabulary. Translating a
  plan is a function from a small typed tree to a Lean term; translating
  arbitrary R is not attempted.
- **The trust is shared.** Under RFC 0084 each query carried its own
  translation into R. Here every query passes through the same model of
  `zutable`, and that model has one test suite.
- **Lean is optional.** A user who never proves anything still gets
  random testing against the model (§5.5), and the package installs and
  exports plans without a Lean toolchain.

### 1.3 Motivating uses

- **Properties of a risk aggregation.** Non-negativity, one row per
  key, the grouped total equal to the ungrouped total, a measure
  monotone in an input column.
- **Equivalence of two queries.** A query rewritten for speed, moved
  from SAS or SQL, or refactored by someone else must give the same
  rows as the one it replaces, for every input. `zuproof::same(q1, q2)`
  states that as one theorem, where such a migration is usually checked
  on a sample of historical data.
- **Assurance for `zutable` itself.** The Lean model is an oracle for
  `zutable`'s executor and emitters whether or not anyone proves
  anything (§7). This is the first deliverable.

### 1.4 What zuproof is not

- Not a query engine. Queries run in `zutable`.
- Not a translator of arbitrary R. Its input is a `zutable` plan.
- Not a proof assistant front end. Proofs that the automatic tactics
  cannot close are written in Lean, by a person, in a file `zuproof`
  generates the statement for.

## 2. Prior art

- **Charon and Aeneas** (Rust to Lean), **Hax** (Rust to Lean and F\*),
  and **gnark-lean-extractor** (Go circuits to Lean) translate
  everyday code into a prover. `zuproof` is the same idea for R queries,
  with a far smaller source language.
- **leanfran** goes both ways for Rust: it compiles Lean's IR to Rust
  that needs no Lean runtime, and it binds Rust functions to Lean
  specifications through Charon and Aeneas.
- **lean-linq** is a typed SQL DSL in Lean 4 with an executable
  semantics. It was RFC 0084's foundation. Here it is prior art for
  modelling queries in Lean; its semantics are SQL's and lean-linq's,
  not `zutable`'s (D5).
- **SeQLean** proves two SQL queries equivalent in Lean, for checking
  text-to-SQL output. **Cosette** proves or refutes SQL equivalences in
  Coq and Rosette, without NULLs; **SQL_Coq** (Benzaken and Contejean)
  and Ricciotti and Cheney's formalisation handle NULLs.
- **Query.jl** implements LINQ on Julia iterables with SQL as a pluggable
  backend (QuerySQLite.jl). It is the model for the LINQ-style verbs
  this RFC asks `zutable` for (§8), not for `zuproof`'s checking.
- **Plausible** is Lean 4's property-based testing library, which
  `zuproof`'s second tier uses (§5.5).

None of these checks queries written in R, or uses a typed query plan as
the input to a prover.

## 3. Scope

In scope for v0.1.0:

- the Lean model of `zutable`'s types, the plan steps `filter`,
  `project`, `aggregate`, `distinct`, `sort` and `limit`, equi-joins,
  and the vocabulary functions on `bool`, `int32`, `string` and `date`;
- translating a plan into a Lean definition;
- row-level claims (`all(...)` over result rows), key claims
  (`!anyDuplicated(...)`), total claims (a sum equal to another sum),
  and equivalence of two queries;
- three tiers of checking (§5.5) and the report (§5.7);
- user translations for `r()` nodes (§5.6);
- the model tested against `zutable` (§7).

Out of scope for v0.1.0: updates (`:=`), lazy sources beyond their plan,
windows, `float64` proofs other than under D8's assumption, and any R
code outside a plan.

## 4. Position in the `zu*` family

- **`zutable`** (RFC 0074) is the only input. `zuproof` reads its plans,
  mirrors its semantics in Lean, and tests that mirror against its
  executor. It asks `zutable` for an exported plan accessor and three
  LINQ-style operations (§8). `zutable` does not depend on `zuproof`.
- **RFC 0084 (`zulinq`)** is superseded (D11). Its analysis of where
  SQL, R and lean-linq disagree informs §6; its requests Z1 to Z4 to
  `zutable` (zutable#112 to zutable#115) were about matching lean-linq's
  semantics and are now `zutable`'s own decision.
- **`zusmt`** could check claims in linear arithmetic faster than Lean
  and without a toolchain. A second checker is Q2.
- **`openlineage`**: column lineage from `zutable`'s plan is a fact a
  Lean model could prove (an output column depends only on the inputs
  the lineage record names). Q7.

## 5. Architecture

### 5.1 The Lean model of zutable

A Lean library, `ZuProof`, shipped in the package repository under
`lean/`:

- **Types.** One Lean type per `zutable` type: `int32` as `Int` with a
  range check that fails like `zutable`'s overflow error, `bool` as
  `Bool`, `string` as `String` compared by bytes (D45), `date` as days
  since the epoch, `float64` as `Float` (D8). Every column value is an
  `Option`, and a NOT NULL column's schema entry carries a proof that it
  is never `none`. The `int32` range is symmetric,
  `-2147483647 .. 2147483647`, because R's `NA_integer_` takes `-2^31`
  (2026-12-10, Stage 1). `date` is `ZuProof.Date`, a structure holding
  its days, not `Int`, so a vocabulary function tells a date from an
  `int32` (2026-12-10, Stage 2).
- **Errors.** `int32` arithmetic in the model is exact, and a `cast()`
  that cannot represent its value gives `none` as a placeholder. The
  value errors `zutable` raises instead are checks of their own:
  `Zt.int32Fail`, `Zt.dateFail` (D38) and `Zt.castFail` give a row's
  `Failure`, and
  `ZuProof.guard` gives a step `Except Failure` its table, with no result
  when any row it evaluates fails. `zutable` evaluates every argument of a
  call for every row (`ifelse`, `case` and `coalesce` included), so a
  step's checks cover every sub-expression on every input row of the step.
  Keeping the checks apart keeps the steps and the vocabulary pure for
  proofs: a claim proven about the exact model holds wherever `zutable`
  returns a result (§6). Decided 2026-12-10, Stage 2.
- **Tables.** A table of schema `s` is a `List (Row s)`. Order is part
  of the value, because `zutable` defines row order for every operation
  (D22). `Row s` is a Lean structure with one `Option` field per column,
  so a plan reads `fun r => r.desk` as §5.2 sketches, and the plan steps
  are generic over the row type (2026-12-10, Stage 1: the spike's
  lemmas and claims went through with structures and core's list
  lemmas alone).
- **Plan steps.** One function per step, written to follow `zutable`'s
  design text: `filter` keeps rows whose predicate is `some true`;
  grouping keeps groups in order of first appearance and makes `none`
  one group; `sort` is stable with `none` last; `join` gives `x`'s order
  and then `y`'s; aggregates follow SQL's null rules, with `sum` and
  `mean` of integers giving `float64` (`zutable` §7.2). Since 2026-12-10
  (Stage 3), `having` is `aggregateHaving key f h` (and
  `aggregateAllHaving` without `by`): `h` sees the group's result row and
  its input rows, so a bare name reads the result and a name inside an
  aggregate's argument the group's rows, as `zutable` D52, amended for
  its zutable#123 (PR zutable#125), decides. `groups key t` lists the groups with their rows, for
  the checks of a step that evaluates per group.
- **Rows as data.** The class `ZuProof.Row` (`lean/ZuProof/Row.lean`)
  gives a row structure its columns (name, type, nullable) and its cells,
  and reads it back from cells. The translator writes an instance for
  every row structure, and the golden generator uses it to print and read
  tables of any plan (2026-12-10, Stage 3).
- **Vocabulary.** One Lean definition per entry of `zt_vocab`, named by
  the entry, with its NA rule (D46): a missing operand gives a missing
  result unless the entry says otherwise. Since 2026-12-10 (Stage 2), every
  entry with a signature on `bool`, `int32`, `string` and `date`, all 52
  of them, in `ZuProof.Zt` and its modules `Arith`, `Compare`, `String`,
  `Date`, `Aggregate` and `Cast`. One definition serves an entry on every
  type where Lean's classes allow (`Zt.eq`, `Zt.min`, `Zt.first`); `cast`
  is `Zt.cast` with one `Zt.Cast` instance per conversion; an entry whose
  signatures differ in kind has one definition each (`+` is `Zt.add`,
  `Zt.dateAdd` and `Zt.intAddDate`). `float64` results (`/`, `^`, `sqrt`,
  `exp`, `log`, `sum` and `mean` of `int32`) are Lean's `Float`, computed
  by the C library as R does, except `sum()` and `mean()`, which are
  `opaque` (D29); claims about them are proven through D16's
  exact reading over `Rat` (Stage 5a), except over `sqrt`, `exp`, `log`
  and `^`, which wait for Mathlib (D20). `upper()` and `lower()` map
  ASCII letters, the part `zutable` D45 fixes, and any other character
  through an `opaque` function, as a locale would (D33); the goldens use
  ASCII for them. `between()` is the
  three-valued `x >= lo & x <= hi`, as both executors and SQL's `BETWEEN`
  compute it.

Built 2026-12-11 (Stage 5a): `float64`'s vocabulary, written once,
generic over a reading `φ` of `float64` (the class `ZuProof.F64` in
`ZuProof.Float64`), and used at two: `Float`, what `zutable` computes,
and `Rat`, D16's exact reading. On `Float` the definitions follow
`zutable` D47 and D48 and R: `NaN` is a value, equal to itself and above
every number; `-0` equals `0`; `%/%` is `floor(x / y)` and `%%`
`x - y * floor(x / y)`; `^` is R's `R_pow()`, whose results differ from
C's `pow()` where an operand is not finite or the base is zero;
`round(x)` is half to even and `round(x, d)` R 4's `fround()`. A mixed
`int32` and `float64` signature is the `float64` one with the `int32`
operand widened exactly (`Zt.widen`). A `float64` key groups by
`Zt.key64`, its bits with every `NaN` one key and `-0` with `0`, and the
key column is the value of the group's first row, as `zutable` gives it.
`cast(x, int32)` of a `float64` takes a whole number within the range and
is otherwise the step's value error; `cast(x, string)` of a `float64` is
not modelled, since `zutable` writes a double's shortest round-trip
digits and Lean's `Float` prints six decimals. `sum()` adds in row order,
where R adds in `long double` on platforms that have one: they agree
within the goldens' tolerance unless partial sums cancel values of very
different sizes, so the aggregate goldens draw from moderate values.
Since D29 that row-order sum is only the code of an `opaque` function,
which the goldens and Plausible run and no proof can unfold.
Likewise `^`: where R has a `long double`, it computes `powl()`, which
can differ from the model's `pow()` by one unit in the last place
(`0.15 ^ 3`), within the same tolerance. On
`Rat`, `sqrt`, `exp`, `log` and `^` have no definition (D20), and
division by zero is Lean's `0`.

Built 2026-12-11 (Stage 6), in `ZuProof.Table` and `ZuProof.Order`, the
steps the v0.1.0 plans have left, each read off `zutable`'s executor where
its design is silent (D4):

- `distinct key t` keeps each row's first occurrence. The translator's
  key is the row's columns, a `float64` through `Zt.key64`, so `NaN`
  equals `NaN`, `-0` equals `0` and `NA` stays apart, as `zutable`'s
  `zt_duplicated_rows()` compares them.
- `sort key cmp t` is core's stable `List.mergeSort`, so ties keep their
  order. `cmp` is `lex` of one `keyCmp desc` per key: `NA` last in either
  direction, and each type's order (`SortKey`): numbers, `false` before
  `true`, strings by code point (UTF-8 bytes, D45), dates by days, and on
  `Float` `F64.lt`, which puts `NaN` above every number and `-0` with
  `0`. A key may read a column the bracket's `select` leaves out
  (`zutable` §5.3): `sortZip key cmp u t` pairs each result row with the
  select's input row, one to one, and sorts the pairs.
- `limit n t` is `t.take n`; `limit = Inf` is `limitAll`, every row.
  `zutable` takes a whole `n` from 0, or `Inf`.
- `joinInner`, `joinLeft`, `joinRight`, `joinFull`, `joinSemi`,
  `joinAnti` (`zutable` §10, D54): a key is an `Option` of the key
  columns, `none` matching nothing, which is how a row with a missing key
  is written under `na_equal = FALSE`; under `TRUE`, `NA` matches `NA`.
  Keys match by value, a `float64` by `Zt.key64`. Pairs come in `x`'s
  order, then `y`'s within a row of `x`. `Multiple.pick` keeps the first,
  the last or every match of a row of `x` (of `y`, for a right join,
  which is the left join of `y` with `x`). A full join is the left join,
  then the rows of `y` no picked pair has, by position: under `first` or
  `last`, a row of `y` that a row of `x` matched but did not pick is one
  of them, as `zutable` gives it. `multiple = "error"` is the check
  `guardMultiple`, `Failure.multiple`, `zutable_multiple_error`; the
  exact result pairs every match. The key columns keep `x`'s names and,
  in a row of `y` alone, take `y`'s values; `suffix` renames the other
  columns the two sides share, an `x` key included.
- The lemmas the automatic script needs for a claim about their results
  (`ZuProof.Lemmas`): a sort keeps its rows (`mem_sort`), and a row of a
  limit, a `distinct` or a `sortZip` is a row of the input, of a join a
  pair of matching rows or a row of one side, for `grind`;
  `nodup_map_distinct` for `!anyDuplicated()` of what `distinct`
  compares; `keyMatch_eq_true`, `Zt.and`, `Zt.not` and `isNone` facts
  for `grind`; and `List.filter_map` in the `zuproof` set, so a `where`
  before or after a `select` reaches one normal form (`same()`, §5.4).

The model is a specification, not an engine: it is written to be read
next to `zutable`'s design document and to be easy to prove things
about, not to be fast.

### 5.2 From plan to Lean

`zuproof::lean_source(q, schema)` builds the query's plan from the
schema alone, without data, with `zutable::zt_plan()` (L0, `zutable`
D65), and prints a Lean file. Its arguments are named as the design had
them: `q` is `zt_plan()`'s `x`, the query, renamed because in examples
`x` is the query's input table, and `schema` takes what `zt_plan()` takes,
one schema or a list of them named by the query's arguments
(2026-12-10, Stage 3). The sketch the design started from:

```lean
-- generated by zuproof from loss_by_desk; do not edit
def loss_by_desk : Table positions_s → Table result_s :=
  ZuProof.filter (fun r => Zt.ne r.desk (some "XVA")) >>>
  ZuProof.aggregate (key := fun r => r.desk)
    (fun g => { loss := Zt.sum (g.map fun r =>
        Zt.ifelse (Zt.gt (Zt.sub r.pnl_stress r.pnl_base) (some 0))
          (Zt.sub r.pnl_stress r.pnl_base) (some 0)) })
```

The syntax is illustrative; Stage 2 fixes it. Each plan node maps to
one model function and each vocabulary call to one `Zt` definition, so
the translation is a fold over the plan with a lookup per node.

Fixed for vocabulary calls on 2026-12-10 (Stage 2), as
`lean/Golden/Vocab.lean` writes them: `Zt.<name>` applied to `Option`
arguments; a literal is `some v`; a variadic call (`coalesce`, `concat`)
takes a list; `%in%` takes its constants as a list; `case` takes a list
of (condition, value) pairs and the default; `date_trunc` takes its unit
as a `Zt.DateUnit`, and a translator refuses any other; `cast` names its
target type by the expected type. A step with checks is
`guard (fun r => firstFail [...]) t` before the step. The syntax of the
steps themselves is Stage 3's.

Fixed 2026-12-10 (Stage 3), in `R/translate.R`. The file imports
`ZuProof` and declares, in a namespace named after the query (the symbol
passed as `q`, else `query`):

- `Row<id>`: one structure per row type, named by the plan node that makes
  it (its position in `nodes`), one `Option` field per column, with an
  instance of `ZuProof.Row`. A column name that is not a plain ASCII
  identifier, or is one of Lean's tokens, is written in guillemets
  (`«a b»`); a name Lean reserves in a structure (`mk`, `rec`, ...) takes
  primes (`rec'`) as its field, and keeps its name as a column.
- `step<id>`: one definition per step, tagged `@[zuproof]` so the automatic
  script unfolds it: `ZuProof.filter`, `project`, `aggregate`,
  `aggregateAll`, `aggregateHaving` or `aggregateAllHaving`.
- `query`: the exact result, the steps in order, which claims are about.
- `run`: the query as `zutable` runs it, `Except ZuProof.Failure`: each
  step's checks as a `guard` before it, on its input rows, or on its
  groups for checks inside aggregates and `having`.

Every name is qualified (`ZuProof.Zt.add`) and every binder typed, so the
file elaborates on its own. Constants are written from their bits or code
points, never through `format()`: an `int32` as a numeral; a `float64` as
`Float.ofBits` of its bits, so `-0`, `NaN` and the infinities survive; a
string with ASCII escapes, `\uHHHH` below U+10000 and UTF-8 above, so the
file is UTF-8; a date as `ZuProof.Date.mk` of its days. The source is the
same in every locale and under any `options()`.

Refused with `zuproof_unsupported_error`, naming what: windows, an
`r()` node where no column holds it (§5.6; a sort key is one), a column
of a type outside the model,
`cast(x, string)` of a `float64` (§5.1), a
`date_trunc()` unit the model lacks, `upper()` and `lower()` of a constant
beyond ASCII (whose value would depend on the locale, D33), and `%in%`
with `NA` in its set. A plan of another version
than 1, or of a shape version 1 does not have, is a `zuproof_plan_error`;
wrong arguments to `lean_source()` a `zuproof_type_error`. `upper()` and
`lower()` of a column are translated, and agree with `zutable` on ASCII
text only (§5.1).

The translator follows the plan `zt_plan()` returns, not the query's text:
where `zutable` folds a constant at plan time, so does the Lean source.
`zutable` once folded `sum(1L)` to `1L`
([zutable#126](https://github.com/pedrobtz/zutable/issues/126)); since its
0.1.0 an aggregate of a constant is planned as a call over the group's
rows, and the golden plan `sum_constant_by_g` checks that the model and
both executors count the rows (2026-12-23).

Built 2026-12-11 (Stage 5a): a plan whose steps compute or carry a
`float64` is translated twice, by the same fold (`lean_reading()`): on
`Float` as before, and in `namespace Exact` (a `noncomputable section`)
over `Rat`, with structures, steps and `query` but no `run`, and beside
it `exactRow<n>`, which reads an input row through
`ZuProof.float64_exact`. A `float64` constant is exact in it, an odd
integer times a power of two from its bits (`lean_rat()`). A plan with
`sqrt`, `exp`, `log` or `^` (on `int32` too), or a constant `NaN` or
infinity, has no exact reading: a comment in the file says why, and
`lean_translate()` returns the refusal, kind `exact`. Every call typed
`float64` is ascribed (`(... : Option Float)`), so Lean never infers the
reading. An exact reading is also written when only a claim computes a
`float64` (`check()` asks for it).

Built 2026-12-11 (Stage 6): `distinct`, `sort` (`order`), `limit` and
`join` translate to the steps of §5.1. A join's step takes both inputs,
`step<id> t u`, and a sort whose key reads the select's input takes that
input's table beside its own (`sortZip`), its checks a `guard` over the
pairs. Under `multiple = "error"` (not for semi and anti joins), `run`
first checks `ZuProof.guardMultiple`, with `x` and `y` swapped for a
right join. The translator recomputes `zutable`'s result columns (keys
under `x`'s names, `suffix` on the clashes) and refuses, with
`zuproof_plan_error`, a join node whose columns, keys, `how`,
`multiple`, `na_equal` or `suffix` are not what it computes or takes, a
sort with no key or a malformed one, and a `limit` that is not a whole
number from 0 or `Inf`.

### 5.3 Where the vocabulary's Lean names live

In `zuproof`, as a table keyed by `zutable`'s vocabulary names, checked
in `zuproof`'s tests to cover every entry. A `zutable` release that adds
an entry fails that test until `zuproof` models it. Moving the Lean name
into `zt_vocab` itself, next to the SQL spelling, is Q3.

Built 2026-12-10 (Stage 2): `vocab_lean_table` in `R/vocabulary.R`, one
row per entry and signature in scope, with `vocab_lean_name(entry,
types)` to look a call up. `zutable` does not export `zt_vocab`, so
`tests/testthat/test-vocab-table.R` reads the vocabulary from its
`?vocabulary` help page, which `zutable` generates from `zt_vocab` (its
§7.1), through `tools::Rd_db("zutable")[["vocabulary.Rd"]]`; no `:::`.
The page has two limits. A type variable is written `T` without the types
it ranges over, so a `T` signature counts as in scope and the model's `T`
is one of the four types. `%in%`, `case` and `cast` are listed without
signatures, so their rows have args `"*"`. The test also checks each row's
Lean name against the goldens, which record the names the Lean compiler
resolved.

### 5.4 Claims

A claim is an R expression over the result's columns, restricted to the
vocabulary plus `all()`, `any()` and `anyDuplicated()`, so it translates
like the query does:

| R claim | Lean statement |
| --- | --- |
| `all(p)` | `∀ t, ∀ r ∈ q t, p r` |
| `!anyDuplicated(k)` | `∀ t, ((q t).map k).Nodup` |
| `zuproof::same(q1, q2)` | `∀ t, q1 t gives a result → q2 t = q1 t` (D25) |
| `zuproof::same_total(q1, q2, col)` | `∀ t, q1 t gives a result → total col (q2 t) = total col (q1 t)` (D25) |

`∀ t` ranges over every list of rows of the input schema, NOT NULL
columns included. Claims about input assumptions, such as unique keys in
the input, are hypotheses: `zuproof::assume(q, !anyDuplicated(id))`.

Built 2026-12-11 (Stage 4), in `R/claims.R`, with the forms D15 fixes;
`same()` and `same_total()` come with Stage 6:

- `claim(q, description, expr)` and `assume(q, expr)` record by the name
  `q` is passed by (a symbol or `pkg::name`), for the session; a repeated
  description, or a repeated assumption, replaces the earlier one.
  `check(q, ...)` reads the records under the same name. The description
  names the claim's statement in Lean, `Claim.«<description>»`, so one
  holding a guillemet or a control character is refused (D27).
- A claim's arguments are typed by `zutable` itself: `zuproof` plans
  `function(<q's formals>) q(...)[, .(zuproof_arg1 = e1, ...)]` and takes
  the last `project` step, whose earlier steps must be `q`'s own plan. An
  argument that is not a `select` expression, an aggregate in it, or a
  condition not of type `bool` is refused with `zuproof_claim_error`.
  Keys of type `float64` are refused until Stage 5a reads them over `Rat`.
- The statement is on the model's exact result, `query t1 ...`. `all(p)`
  is `∀ r ∈ res, P = some true`, `any(p)` is `∃ r ∈ res, P = some true`,
  and the key forms are `(res.map fun r => K).Nodup` over the keys as an
  `Option` tuple, so `NA` equals `NA` as `anyDuplicated()` counts. When an
  argument carries checks (an `int32` result out of range, a `cast()`),
  the form is conjoined with `∀ r ∈ res, ZuProof.firstFail [...] = none`:
  a row on which `zutable` raises a value error evaluating the claim
  makes it false, as `isTRUE()` would.
- The hypotheses: every NOT NULL column of an input holds no `NA`
  (`r.c.isSome = true`), and each assumption, stated on the input in the
  same forms.
- A bare name is a column of the result (of the input, in an
  assumption); any other is a `zuproof_claim_error`. A variable of the
  session is `zutable`'s `..x`, read by `claim()` or `assume()` when it is
  called, its value recorded and printed under the claim (D32). `Inf` and
  `NaN` are numbers.

Built 2026-12-11 (Stage 6): `same(q1, q2)` and `same_total(q1, q2, col)`
are functions that record a claim about `q1`, as `claim()` does, with a
description made from the call ("same rows as q2", "same total of col as
q2"), so `check(q1, schema)` checks them with `q1`'s other claims; the
vignette's sketch, a call that stands alone, became that (decided here,
since the design gave the forms but not how they are recorded). `q2` must
take the same arguments, and is recorded as it is when `same()` is called.

- "The same" is `identical()`'s equality on the results: the same columns
  in order, of the same types (else `zuproof_claim_error`), and per row
  the same values, `NA` equal to `NA`, `NaN` to `NaN`, `-0` to `0`, `NA`
  not `NaN`. In Lean each row becomes a `List ZuProof.Key`, a `float64`
  through `Zt.key64` on `Float` and as the rational on the exact reading,
  and the two results' lists are equal; in R, `same_rows()`, column by
  column `identical()`, decides the round trip.
- `same_total()` compares the queries `q(...)[, .(zuproof_total =
  sum(col))]` of each, built in R and translated like any query: `sum()`
  is `zutable`'s, typed by `zutable`.
- `q2` is translated in a namespace nested in `q1`'s, `<q1>.Other<k>`, with
  `q1`'s input row structures (`lean_translate()`'s `shared`, matched by
  input name, since the two plans can number their inputs differently),
  so the theorem is `∀ t1 ..., hyps → R(query t1 ...) = R(Other1.query
  ...)`. Tier 2 runs both queries' `run` on each random table and, like a
  claim, counts a table where either has no result (a value error) as no
  test. D25 (2026-12-11) changed both tiers, below.
- An `r()` node in either query is refused, `zuproof_unsupported_error`
  of kind `same`: comparing axioms needs the tier-2-in-R path of D19 for
  two queries, which v0.1.0 does not need. When either query calls
  `sum()` or `mean()` of numbers, tier 2 runs both in `zutable` on each
  random table (D29), and judges them as the replay does.

Decided 2026-12-11 (D25, issue zuproof#26): `same(q1, q2)` is a refinement.
`q2` gives a result wherever `q1` does, with the same rows; where `q1`
raises a value error nothing is claimed. Equivalence is `same(q1, q2)`
and `same(q2, q1)`. `same_total()` follows the same rule.

- Tier 2 counts a table where `q1` succeeds and `q2` raises as a
  counterexample, and a table where `q1` raises as no test.
- When `q2`'s `run` has a check that can fail (`lean_translate()`'s
  `checks`), tier 1 conjoins `(run t1 ...).isOk = true →
  (Other1.run ...).isOk = true` to the rows statement, and the proof
  module proves the two parts as `claimN_ok`, on `run`, and
  `claimN_rows`, on `query`. On the exact reading the `ok` part is
  proven on `Float`, where `run` lives. When `q2` has no check, the
  statement is unchanged. Lemmas in the `zuproof` simp set reduce `isOk`
  of a `run` to its checks (`toBool_guard`, `toBool_guardMultiple`), so
  the automatic script proves the part for a rewrite that keeps or drops
  a check, such as a filter moved before a checked `select`.
- The counterexample is replayed through `zutable`. The replay
  (`check_replay_pair()`) runs `q1`, then `q2`, and reports which raised
  (`raised`): the claim is violated when `q2` raises where `q1` gives a
  result, and the report prints `zutable`'s error. `zutable`'s
  `zutable_multiple_error` (a join's `multiple = "error"`) is a value
  error here, as `zutable_value_error` is.

### 5.5 Three tiers of checking

1. **Automatic.** `zuproof` tries a fixed tactic script on each theorem:
   unfolding the query and the model, then `simp` with the model's
   lemmas, `omega`, `grind` and `decide` (`zuproof_auto`, in
   `ZuProof.Tactic`). Many row-level claims about `filter`, `select` and
   integer arithmetic close here. `grind` joined the script in the spike
   (2026-12-10): "every group has a row" needs a model lemma whose
   hypothesis `simp` has rewritten, and `grind` finds it by e-matching.
2. **Tested.** If no proof is found, Plausible tests the theorem on
   random tables, with `NA`s, empty groups, duplicate keys and ties. A
   counterexample is printed back as a small R data.frame.
3. **Proven by hand.** The user, or a colleague who writes Lean, proves
   the generated statement in `Proofs/<query>.lean`, under the directory
   of Lean modules passed as `check(lean = )` (D17). `zuproof`
   regenerates statements, never proofs, and reports a proof that no
   longer matches its statement as broken. D27 fixes how a proof names
   its statement and what "broken" means.

The report says which tier each claim reached. "Tested" is never shown
as "proven".

Built 2026-12-11 (Stage 4), in `R/check.R` and `ZuProof.Sample`:

- Tier 1 is `lake build` of one module per claim holding its theorem,
  closed by `zuproof_auto [query]`; the module builds or the claim is not
  proven. An `example` beside it checks that the theorem states the
  claim's own definition.
- Tier 2 tests the claim on `run`, the result `zutable` gives: an input on
  which `run` fails passes, since `zutable` gives no result to be wrong
  about. It runs with `lake lean` on a test module, `tests` random input
  tables of up to 30 rows from a recorded `seed`. Each cell is `NA` one
  time in four (in a nullable column) and otherwise drawn from a small
  pool (`int32` -2 to 3, `""`, `"a"`, `"b"`, `"c"`, six dates around
  1970), so duplicate keys, ties and empty groups are common. Inputs that
  do not meet the hypotheses are discarded, not counted as passes.
- Statuses: `proven`; `tested`, no counterexample in the tables tried;
  `false`, with the counterexample, a data frame per input that `check()`
  replays through `zutable` (the report says so if the replay does not
  violate the claim, a model bug); and `unknown`, Plausible gave up
  because too few tables met the hypotheses. Plausible's output reaches R through
  `#zuproof` marker lines, and the tables as R source
  (`ZuProof.RSource`, the golden writer), read by an evaluator that
  accepts only what that writer prints.

Decided 2026-12-11, for Stages 5a and 5b:

- A claim on a `float64` query goes through tier 1 twice: on the `Float`
  query as it is, which needs no axiom when the claim does not look at
  values, then on its exact reading over `Rat` under
  `ZuProof.float64_exact` (D16).
- A claim whose exact reading needs `sqrt`, `exp`, `log` or `^` skips
  tier 1, with the reason recorded on that claim and printed in the
  report, and still goes through tier 2; `check()` never stops for one
  claim (D20). `ZuProof.Sample.float64` draws from a pool that includes
  `NaN`, both infinities, `-0` and large values.
- When the query has a level-1 `r()` node (§5.6), tier 2 runs in R:
  tables drawn by the same seeded generator, the query run through
  `zutable`, `r()` node included, and each result judged by
  `claim_eval()`, D15's `isTRUE()`. The status is `tested`, with the note
  "tested in zutable; r() not modelled" (D19). So does a query that
  calls `sum()` or `mean()` of numbers, noted "tested in zutable; R's
  sum() and mean() not modelled" (D29).

Built 2026-12-11 (Stage 5a): tier 1 builds `ProofN`, the claim on
`Float`, and when that fails and the claim has an exact reading,
`ExactN`: `claimN_exact_all`, the claim for every input of the exact
reading, closed by the same script, and `claimN_exact_holds`, the claim
on every input of the query read through `exactRow<n>`, which is what
makes `float64_exact` an axiom of the proof. D20's "skips tier 1" is
built as skipping the exact pass: the `Float` pass needs no exact reading
and still runs, so a claim that does not look at values (one row per
key) on a query with `sqrt()` is proven with no axiom. A claim whose
exact reading is refused (its own arguments, the query, or an assumption
needing what the reading lacks) records the refusal, which the report
prints, and goes to tier 2. The `Float` pass is cheap only while `grind`
does not case-split `Float` values: the lemma that splits an `Option` a
definition binds is stated for `Rat` alone, after the split on `Float`
ran for minutes. `ZuProof.Sample.float64` draws from -1.5, both zeros,
0.5, 1, 2, `NaN`, both infinities and ±1e300.

Decided 2026-12-11 (D26, issue zuproof#22): every proof and test run has a
wall-clock limit, `check(timeout = 120)`, in seconds.

- A proof run (`ProofN` or `ExactN`) that reaches the limit is stopped
  and the claim is not proven; the report prints "no proof: stopped
  after N s" under it, as D20's reasons are printed, and tier 2 runs.
- A test run that reaches it gives `unknown`, printed "unknown: testing
  stopped after N s".
- The runs every claim needs, the `Claims` module and a level-3 `r()`
  node's `Diff` module, stop `check()` with `zuproof_lean_error` (field
  `timeout`) when they reach it.
- The first build of a project compiles the model and Plausible, minutes
  on a new machine. `check()` builds the `ZuProof` library first, with
  no limit, so the limit counts only a query's own modules. A failed
  build of it is a `zuproof_lean_error` too.
- The report keeps the limit (`timeout`) and, per claim, which runs were
  stopped (`stopped`: `"proof"`, `"test"`).
- `grind` is not bounded (`grind (ematch := 2)` was left out): a bound
  that is not calibrated against the whole suite could fail proofs that
  pass now, and the limit already stops a run that does not end.

Decided 2026-12-11 (D31, issue zuproof#58): a claim proven on the exact reading,
by the script or by hand, goes through tier 2 too. A counterexample that
`zutable` replays as one makes it `false`, noted "proven on the exact
reading only"; otherwise it stays `proven`, and the report prints what
tier 2 found under its axioms. The claim keeps its reading and axioms
either way (`tier2` holds tier 2's status).

Built 2026-12-11 (Stage 7, D27), in `R/proofs.R` and `ZuProof.Hand`:

- `Claims.lean` declares each claim's statement, the one `ProofN`
  proves, as `abbrev Claim.«<description>» : Prop`, and, where the claim
  has an exact reading, the one `ExactN` proves as `claimN_exact_all`, as
  `Claim.«<description>».exact`. `check()` writes `Checks/<query>.lean`,
  which imports the claims, for a query whose name is a plain identifier.
- `check(lean = )` adds the modules under `Proofs/` as the library
  `UserProofs`, `srcDir` the user's directory and `globs =
  ["Proofs.+"]`, beside `User`; a directory with only `Proofs/` is a
  valid `lean`, and a file under `Proofs/` whose name is not a module's
  is left out.
- A claim with a hand proof goes to it before tier 1. `check()` builds
  `Proofs.<query>`, then asks Lean's kernel, through `zuproof_kernel`
  (D35), per claim: no `Proof.«<description>»`, or the kernel adds
  `<the statement as generated now> := Proof.«…»`, or else the exact
  reading's `Claim.«…».exact := Proof.«…»`, or neither (its type is
  another, or the kernel refuses it otherwise). A proof on the exact
  reading is carried to every input of the query by `LiftN.lean`, which
  imports the claims alone: `claimN_exact_lift (claimN_exact_all :
  Claim.«…».exact) : <claimN_exact_holds's statement>`, which the kernel
  applies to the user's theorem. (Until D35, a probe, `ZuProof.Hand`,
  chose a `HandN.lean` or `HandExactN.lean` to build, and its `#print
  axioms` was the report's list.)
- When the file does not build, Lean cannot say which claims it proves:
  a claim whose name the file holds, outside comments
  (`«<description>»`, or a plain description as an identifier), is
  broken; the others go to tier 1. So when the kernel's check of the file
  runs past the time limit.
- The report prints "proven by hand", or "broken" with why (`build`, the
  file does not build; `type`, the theorem's type is not the statement;
  `check`, Lean's kernel does not accept it as a proof of the statement;
  `axioms`, it rests on an axiom `check()` does not accept, D37;
  `kernel`, Lean's kernel does not accept a module of the user's it rests
  on when it replays it, D36; `stopped`, at the time limit), the first
  lines of Lean's error, and what tier 2 found. A hand proof stopped at
  the limit is `"hand"` in the claim's `stopped`; so is a file whose build
  reached it.

### 5.6 User translations for r() nodes

An `r(f(x), type)` node calls a function the vocabulary does not cover.
The user can say how much Lean should know about it, at three levels:

1. **Opaque (default).** `f` becomes a Lean `axiom` of the declared
   type, so the report's axioms name it. It is a function of the whole
   column, and of the group's column inside an aggregate, not of a row,
   because `zutable` evaluates `r()` that way (D18). Claims that do not
   depend on its values, such as one row per key, can still be proven;
   tier 2 runs in R (D19).
2. **Claimed equal.** The user gives a Lean definition and claims the R
   function computes it:

   ```r
   zuproof::lean_as(loss, "Risk.loss", type = float64(float64, float64))
   ```

   In Lean this is an `axiom` stating `R.loss = Risk.loss`. `lean_as()`
   takes the name only: the definition is in the directory of Lean
   modules passed as `check(lean = )` (D17). `zuproof` tests the claim on
   10000 inputs, running the R function and the Lean definition, and
   stops `check()` with `zuproof_translation_error` on a difference
   (D21). For a `float64` signature the definition is generic over the
   number type, so `Float` and D16's `Rat` reading share it.
3. **Derived.** If `f`'s body uses only vocabulary functions, as in
   `function(x, y) ifelse(y - x > 0, y - x, 0)`, `zuproof` translates it
   like a plan expression, with the same trust as the core.

The RFC's roxygen tag, `@lean Risk.loss`, is not in 0.1.0 (D22).

Built 2026-12-11 (Stage 5b):

- A node `r(g(a1, ...), type)` is read at level 2 when `g` is a name
  that, in the query's environment, is the very function `lean_as()`
  recorded under it; at level 3 when it is another closure whose
  arguments are all bare columns and whose body `zutable` plans as one
  vocabulary expression of the node's type on them; otherwise at level
  1. A `lean_as()` function called on other than its signature's
  columns, or declared another type, is a `zuproof_type_error`.
- Level 1 is `axiom <query>.r<k> : List (Option A1) -> ... -> List
  (Option T)`, one per call, by its position in the plan (D30; one per R
  code and types before), and `<query>.Exact.r<k>` on the exact reading.
  Inside an aggregate it takes the group's key first, `κ -> List ...`,
  `κ` the type of the key tuple. A row reads it at its position (`ZuProof.rCell`, with
  `filterIdx`, `projectIdx` and `guardIdx`, and `grp.mapIdx` inside an
  aggregate), one value recycled as `zutable` recycles it. The query's
  declarations are then `noncomputable`. Where no column holds the node
  it is refused, `zuproof_unsupported_error` of kind `"r"`: a `by` key,
  a group-level expression outside an aggregate's argument (`having`).
  A claim or assumption calling `r()` is a `zuproof_claim_error` (D15).
- Level 2 is `opaque <query>.R.<f> : type_of% @Def := @Def` with
  `axiom <query>.R.<f>_eq : @R.<f> = @Def`, so the report's axioms name
  the translation and Plausible still runs the query; the automatic
  script unfolds `R.<f>_eq` and `Def`. A query with a level-2 node needs
  `check(lean = )`, and `check()` refuses one without
  (`zuproof_type_error`).
- Level 3 is tested by the same differential test as level 2, against
  its body read as vocabulary, beyond what level 3 above says. Reason:
  the node runs R's own functions, which are not `zutable`'s
  vocabulary: this section's `ifelse(y - x > 0, y - x, 0)` is `NA` in R
  where `zutable`'s `ifelse()` gives `NaN` (its `NaN > 0` is `TRUE`), and
  `v + 1L` past the `int32` limit is `NA` in R and a value error in
  `zutable`. A proof about the body read as vocabulary would be about
  another function, so a difference stops `check()` as it does at level
  2, and the example above, on a `float64` column, is stopped at `NaN`:
  its translation is `lean_as()`'s, whose definition says what R gives
  there.
- The differential test (D21) is one Lean file per query,
  `Checks/Q<md5>/Diff.lean`, run before any proof: one test per function
  and signature, its inputs drawn by `ZuProof.Differential` (the edge
  grid crossed, last argument fastest, cut at 10000, then random bits
  from `check()`'s seed, `NA` one time in sixteen, strings of up to four
  code points), its outputs and a `fail` flag where the definition gives
  no value `zutable` could hold. R runs the function through `zutable`'s
  own `r()` on the whole column, in order and reversed, and compares
  (`diff_same()`). The file also checks that a `float64` definition
  takes `Rat`. A function R fails on is a `zuproof_translation_error`
  too, and so is a definition Lean cannot evaluate.
- The user's directory is the Lake library `User`: `srcDir` its absolute
  path, `roots` its top-level module names. The query's file imports
  every module of it except `Proofs/` (the hand proofs, which import the
  generated claims, D27), hidden files and directories, and a
  top-level `lakefile.lean`. Refused (`zuproof_type_error`): a path that
  is not an existing directory, a directory with no module, a module
  path part that is not an ASCII Lean identifier, and a root of Lean's,
  Plausible's or zuproof's own (`Checks`, `ZuProof`, `Plausible`,
  `Init`, `Lean`, `Std`, `Lake`, `Golden`, `Test`, `GenGolden`). A hand
  proof imports `Checks.<query>`, which imports
  `Checks.Q<md5 of the query's name>.Claims` (D27). A new user
  directory alone does not make Lake resolve the dependencies again.
- Tier 2 in R (D19, and D29 for `sum()` and `mean()`):
  `Checks/Q<md5>/Sample.lean` draws `tests` tables
  with Plausible's generators, from the seed and at the sizes Plausible
  tries a claim on (`ZuProof.Sample.tables`). R discards a table an
  assumption fails on, runs the query in `zutable` (a value error is no
  result, and fails no claim, as in Lean's tests), and judges the claim
  with `claim_eval()`. A counterexample is shrunk by dropping rows while
  the claim still fails; the status is `unknown` when no table met the
  assumptions.

### 5.7 The report and its axioms

For every proven claim `zuproof` asks Lean's kernel for the axioms the
proof rests on, `Lean.collectAxioms` in `zuproof_kernel` (D35), and
lists every one except Lean's own three, `propext`, `Classical.choice`
and `Quot.sound`. A proof counts only on those three,
`ZuProof.float64_exact` and the query's own (D37): one on `sorryAx`, on
the axioms `native_decide` generates (`*._native.native_decide.ax_*`)
or on an axiom of the user's is not proven. Each level-1 `r()` node,
each level-2 translation and the `float64` reading are axioms, so the
report shows exactly what a proof rests on:

```text
loss is never negative   proven
  axioms: Risk.loss_eq (tested on 10000 inputs)
```

`ZuProof.float64_exact` is printed with the gloss "float64 read as exact
rationals: no rounding, NaN or infinities" (D16).

The list comes from Lean, not from `zuproof`'s bookkeeping, so a reviewer
can rerun `#print axioms` without trusting `zuproof`: on modules that do
not rewrite what Lean stores (D35), it lists the same.

Until Stage 5a (2026-12-11), the report lists no axioms: it shows each
claim's status, the assumptions, the seed and the number of tables, and a
counterexample under a false claim. It neither prints an axioms line nor
says "none beyond Lean's own", which only `#print axioms` may say.

Built 2026-12-11 (Stage 5a): each proof module ends, after its namespace,
with `#print axioms` of its theorem's full name, and `check()` reads the
message from `lake build`'s output (`axioms_read()`), the first time and
when Lake replays it, as a set: the names between the brackets, split at
commas outside guillemets, over the lines Lean breaks a long list into.
The last message about the theorem counts, since the query's name, the
theorem's namespace, may hold the message's own words. The report keeps
the whole set (`axioms`) and the reading (`"float"` or `"exact"`) per
proven claim, and prints the set less Lean's three, "none beyond Lean's
own" when that is empty. A claim proven by hand lists the axioms of
`claimN_hand` (or `claimN_exact_holds` on the exact reading), the theorem
Lean checked against the statement, so `sorryAx` and an `axiom` the user
declared show (D27). A claim proven on the exact reading whose inputs
hold no `float64` (the query computes one from `int32`) has no
`float64_exact` in its set, so the report adds the gloss on its own
line: "exact reading: float64 read as exact rationals: no rounding, NaN
or infinities".

Changed 2026-12-11 (D34 to D37, issues zuproof#37, zuproof#38, zuproof#59): no file prints
what the report reads. `check()` builds the proof modules (`ProofN`,
`ExactN`, `LiftN`, the user's `Proofs/<query>.lean`), then runs
`zuproof_kernel` under the time limit, twice at most: once on the hand
proofs (which statement each proves, its axioms, and which of the user's
modules the file imports), once on the axioms of the script's theorems
and of the lifted hand proofs. The report keeps the whole set (`axioms`),
in `#print axioms`'s order, by name. A proof whose set holds an axiom
outside D37's list is not proven: a hand proof is broken (`reason`
`"axioms"`, the others in `hand$axioms`), a proof by the script leaves
the claim to tier 2 (`unaccepted`, printed "no proof: the script's proof
rests on …"). Before a proof that rests on the user's modules counts,
Lean's kernel replays them (`leanchecker`, D36).

### 5.8 Running Lean from R

`zuproof::check()` writes a Lake project into a cache directory with the
generated sources and the user's proofs, depending on the `ZuProof`
library at the version the R package pins, and runs `lake build`. It
needs `elan` and `lake` on the `PATH`. Without them, `check()` stops
with a message, and `lean_source()` still works. Toolchain management
from R is Q6.

Built 2026-12-11 (Stage 4). The project is
`tools::R_user_dir("zuproof", "cache")/project`: `lean-toolchain` holds
the release `lean/` pins, `lakefile.toml` requires `zuproof` from a local
copy of `lean/` when the option `zuproof.lean_path` or `ZUPROOF_LEAN_PATH`
names one (the tests and CI use it), and otherwise from
`github.com/pedrobtz/zuproof`, `subDir = "lean"`, at the commit the R
package pins (`zuproof_lean_rev`, D28). Each query's modules are under
`Checks/Q<12 hex digits of the MD5 of its name>/` (`Query`, `Claims`,
`ProofN`, `TestN`), so names beyond ASCII or differing in case only do
not collide. Beside them, `Checks/<query>.lean`, for a query whose name
is a plain Lean identifier, imports its claims, for hand proofs to import
by a name a person can write (D27). `lake` runs with the project as its working directory,
since elan reads `lean-toolchain` from there, and its output is read as
UTF-8.

Built 2026-12-11 (D26): `lake_run()` takes a limit in seconds, which
`system2(timeout = )` enforces; 0 or `Inf` is none, and a fraction of a
second is not one R can set. R stops the process group when the limit is
reached (SIGINT, then SIGTERM and SIGKILL; a job object on Windows), so
the `lean` processes `lake` started are stopped with it. A run is read as
stopped only when its status is 124 and it took the limit, so a `lake`
that exits 124 by itself is not. The output goes to a file, read back as
UTF-8, not through a pipe: on Windows R stops a piped command at the
limit with `TerminateProcess()` on that process alone and never
terminates its job (`src/gnuwin32/run.c`, R 4.6.2), so `lean` ran on
until R exited; the Windows legs found it.

## 6. Where the guarantee can fail

- **The model differs from `zutable`.** Covered by §7. A difference
  found there is a bug in the model or in `zutable`, decided against
  `zutable`'s design document, which outranks both implementations.
- **`float64`.** Lean's `Float` is a structure over an IEEE model whose
  `+ - * / < ≤ sqrt ofBits` the kernel evaluates (only `exp`, `log` and
  `pow` are opaque), as of v4.36.0. A claim that does not look at
  `float64` values is proven on `Float` with no axiom. Otherwise tier 1
  reads the query over exact rationals under
  `axiom ZuProof.float64_exact : Float → Rat`, which the report lists
  (D16). The axiom is an unknown reading with no laws, so it is
  consistent (`fun _ => 0` satisfies it), and a proof under it holds for
  every rational reading of the inputs. That proves the formula, not the
  rounding, `NaN` or the infinities, which tier 2 tests (D20), after the
  proof too: a counterexample `zutable` confirms makes the claim false
  (D31). `sum()` and `mean()` are `opaque` on `Float`, so a proof holds
  for every way R might add, `long double` or not (D29).
- **Integer overflow.** `zutable` errors on `int32` overflow. The model
  does the same, so a claim proven about a result also holds whenever
  `zutable` returns one; inputs that overflow have no result to claim
  about. The model's arithmetic is exact and the overflow a separate check
  per step (§5.1), so a claim proven about the exact query is sound where
  `zutable` returns a result. A claim that holds only because overflowing
  inputs have no result, such as a sum below `2^31`, needs the step's
  checks as a hypothesis (2026-12-10, Stage 2). For `same(q1, q2)` an
  input on which `q2` overflows and `q1` does not is a counterexample
  (D25), so a rewrite that overflows where the original does not, such
  as `(v + 2147483647L) - 2147483647L` for `v`, is false.
- **Inputs outside the schema.** `zutable` enforces schemas, including
  NOT NULL, before planning. Claims hold for every input that passes,
  which is every input `zutable` accepts.
- **`r()` nodes.** A level-1 node is an axiom of its whole columns, so
  a proof holds for every function R could compute there, including one
  that depends on row order or on the rows of other groups (D18). Each
  call is its own axiom, and one in an aggregate a function of the
  group's key too, so two calls of the same code, or two groups with the
  same rows, need not agree (D30). A
  level-2 or level-3 translation is tested on 10000 inputs, not proven:
  a function that differs from its translation on inputs the test does
  not draw makes a proof about it wrong, and the report names its axiom
  (Stage 5b).
- **Time.** A claim whose proof does not end within `check()`'s limit is
  tested, not proven (D26). The limit changes which tier a claim
  reaches, never what a proof means; a slower machine proves fewer
  claims, not different ones.
- **Locale.** `upper()` and `lower()` of characters beyond ASCII depend
  on the platform's locale in `zutable`; the model leaves them unknown,
  so a proof holds under every locale (D33).
- **The user's Lean.** The modules of `check(lean = )` and the hand
  proofs are input `zuproof` does not trust (D34 to D37): the generated
  modules import none of them unless the query has a `lean_as()` node,
  every verdict on a proof is the kernel's, through `zuproof_kernel`,
  which runs none of their code, and the kernel replays each of them a
  proof rests on. Two exposures remain. A `lean_as()` query imports the
  user's modules into its generated ones, so an instance or notation
  there can change what a claim's statement means as Lean elaborates it
  (zuproof#37's override of `<` on `Int`, through a `lean_as()` module). And
  Lean runs a module's own code while it builds it (`#eval`, `run_cmd`,
  the initializers of what it imports), with the user's rights: such code
  can rewrite the files Lean wrote, which `zuproof` then reads. `zuproof`
  checks what Lean built, not what the user's code did around it.
- **Hypotheses.** A claim proven under `assume()` holds only where the
  assumption does. `zuproof` can emit a runtime check for each hypothesis
  (Q4).

## 7. Validating the model against zutable

The model is executable, so it is also an oracle:

- A Lean program evaluates each test plan on generated tables, with
  `NA`, empty and single-row tables, duplicate keys and ties, and writes
  inputs and expected rows to `tests/testthat/golden/`.
- A golden file is R source, one `list()` expression of typed vectors,
  read with base R's `parse()`, so the golden tests run in every
  `R CMD check` leg with no dependency beyond `zutable`: strings are
  ASCII with `\u{...}` escapes, and doubles that are not whole numbers
  below `2^53` are C99 hexadecimal literals, which R reads without
  rounding. Each file records its plan, its query, its seed and the
  Lean version that wrote it. The generator also writes values whose R
  spelling the suite knows, to check the writer itself. Chosen over
  JSON, which needs a package to read (2026-12-10, Stage 1).
- R tests run the same plans in `zutable`'s local executor and, where
  installed, through its DuckDB emitter, and compare row for row,
  exactly except for `float64`, which is compared with a tolerance and
  reported. The tolerance is `all.equal()`'s, `sqrt(.Machine$double.eps)`,
  relative to the larger of 1 and the expected value; `NA`, `NaN` and
  the infinities equal only themselves (2026-12-10, Stage 1).
- Every vocabulary entry has at least one golden case, so a new entry
  without a model fails (`tests/testthat/test-vocab-table.R`, Stage 2).
- The vocabulary goldens (`golden/vocab/`, Stage 2) run each plan on an
  empty table, an all-`NA` row, a grid that pairs every value of each
  column's domain with every value of its sibling's, and seeded random
  tables. A plan that can fail also runs on one-row tables at the edge,
  the `int32` limit at `limit - 1`, `limit` and `limit + 1` at both ends.
  Where the model has no result, the case records the failure, and the
  test expects `zutable_value_error`, or an error on DuckDB.
- 2026-12-10: the DuckDB comparison calls zutable's internal emitter from
  the tests, by the maintainer's choice, until zutable exports an entry
  point; a zutable refactor can break it. `zt_sql_expr()` is reached with
  `utils::getFromNamespace()` in `tests/testthat/helper-duckdb.R` only, and
  the tests skip naming the function if `zutable` no longer has it. Since
  the merge (2026-12-31, #181) the emitter is this package's own code, so
  `tests/testthat/helper-proof-duckdb.R` takes it from the namespace with
  `get()` and a missing one is an error, not a skip: losing it is the
  regression the comparison exists to catch. The
  emitter spells expressions; the helper puts them into one `SELECT` per
  step of the plan record, with `GROUP BY` for `by` and the input row's
  position for `zutable`'s row order (D22). Since 2026-12-11 (Stage 6)
  the helper reads `zt_plan()`'s nodes instead of the plan record, which
  a join does not keep, turning each version 1 expression back into the
  node the emitter takes; it writes `distinct` as `GROUP BY` of every
  column, a sort as `row_number()` over the keys (`NULLS LAST`) and the
  rows' position, `limit` as `LIMIT`, and a join from its matching
  pairs, `IS NOT DISTINCT FROM` under `na_equal = TRUE`, `multiple`
  picked by `row_number()` per row, and `multiple = "error"` as a count
  query run first.
- Disagreements found, each decided against `zutable` by its design (D4),
  filed there, and left out of the comparison by
  `tests/testthat/helper-golden-known.R`. A test of its own skips naming
  each issue while the disagreement lasts and fails once it is fixed
  (2026-12-10, Stage 2):
  - [zutable#117](https://github.com/pedrobtz/zutable/issues/117):
    `abs()` of an `int32` returns its argument, in both executors;
  - [zutable#118](https://github.com/pedrobtz/zutable/issues/118):
    `round(x, digits)` of an `int32` ignores `digits`, in both;
  - [zutable#119](https://github.com/pedrobtz/zutable/issues/119):
    `cast(bool, string)` of no values gives a logical vector, local;
  - [zutable#120](https://github.com/pedrobtz/zutable/issues/120): an
    `int32` result of `-2^31` is `NA` on DuckDB, not an overflow error;
  - [zutable#121](https://github.com/pedrobtz/zutable/issues/121): DuckDB's
    `cast()` from text accepts what the local executor refuses, and the
    reverse for `bool` with spaces.

  Where `zutable`'s design document is silent on a detail (which texts
  `cast()` reads), the local executor, the reference `zutable` builds
  every operator on first, is the semantics the model follows.

- Since 2026-12-10 (Stage 3) the golden plans are translated, not written
  by hand: `tools/golden-plans.R` runs `lean_source()`'s translator on the
  plans of `tests/testthat/helper-golden-plans.R` and writes
  `lean/Golden/Gen/`, which `lean/GenGolden.lean` runs on the inputs of
  `lean/Golden/Core.lean` and `Vocab.lean`. `tools/golden.sh` does both,
  and `lean.yaml` fails when either differs from the committed files. The
  DuckDB helper composes chained brackets and `having`.
- The translator end to end (Stage 3): `tests/testthat/test-translate-lean.R`
  translates every golden plan, has Lean compile and run each on the
  golden inputs, and compares the rows Lean prints, with the input Lean
  echoes, to what `zutable`'s local executor returns on that input.
- The steps goldens (`golden/steps/`, Stage 6) run each `distinct`,
  `sort`, `limit` and `join` plan on the inputs of
  `lean/Golden/Steps.lean`: empty tables, tables with rows equal in every
  column, repeated and `NA` keys, `NaN`, both zeros and both infinities,
  text beyond ASCII, a row of `x` that matches two rows of `y`, rows that
  match nothing, the `int32` limits, `limit = 3` at 0, 2, 3 and 4 rows,
  and seeded random pairs. A golden case records each named input, so a
  plan of two tables has both; the model's `multiple` error is expected
  as `zutable_multiple_error`.

This is the "oracle, not coverage" check `zutable`'s assurance standard
asks for, and it is useful to `zutable` before any user writes a claim.

## 8. Requests to zutable

`zuproof` 0.1.0 needs one of these; the rest make `zutable`'s queries
LINQ-like enough to state the claims risk work needs. L0 is done; the
rest are unfiled.

- **L0, a plan accessor.** Done 2026-12-10: `zutable::zt_plan(x, schema)`
  (`zutable` D65, [pedrobtz/zutable#116](https://github.com/pedrobtz/zutable/issues/116),
  PR zutable#122) returns the typed plan as a documented list, `version` (`1L`)
  and `nodes`, for a query given as a function of its inputs. The
  translator (§5.2) reads it and refuses other versions. Asked for as
  `plan(x, schema)`; `zutable` named it.
- **L1, a list aggregate.** `list(x)` as an aggregate, giving a typed
  `list(T)` column per group, as DuckDB's `list()` and Spark's
  `collect_list`. This is LINQ's `GroupBy` with groups kept.
- **L2, `unnest`.** The inverse of L1, LINQ's `SelectMany`.
- **L3, ordered windows.** `row_number()` and `rank()` in
  `over(..., order = )`, listed in `zutable` §18. Top-N per group, which
  VaR and ES need, depends on it.

Each has a SQL spelling in DuckDB and Spark, so plans using them can
still leave the local executor.

## 9. Testing

- The golden comparison of §7.
- Translation snapshots: the Lean source for a fixed set of plans.
- Every tier of §5.5 on claims known to be true, known to be false (the
  counterexample must come back as R data), and unprovable by the
  automatic script.
- `zuproof_kernel`'s answers, read strictly, on proofs with and without
  user axioms, and on files that redefine `#print axioms`, rewrite the
  axioms Lean stores, add a declaration the kernel never checked, or rest
  on `sorry` or `native_decide` (D34 to D37).
- Tests that need a Lean toolchain skip without one; CI installs it.

## 10. Roadmap

The order of work, its stages and their exit criteria are in
[roadmap.md](roadmap.md).

**The spike (Stage 1) says go, 2026-12-10.** The model agrees with
`zutable`'s local executor on every golden case of `filter`, `project`
and `aggregate` with `sum` and `count`; the automatic script proves
eight known-true claims and not the known-false one, for which Plausible
finds a counterexample; and `lake build` of a one-query project from R
takes about a second once ZuProof is built. D13 is confirmed; its entry
has the measurements.

## 11. Decisions

- **D1.** Admit `zuproof`, on §1.2: no tool checks R queries in a
  prover, and the model doubles as an oracle for `zutable`.
- **D2.** Queries are written in R and checked in Lean, not the
  reverse.
- **D3.** The only input is a `zutable` plan. Arbitrary R code is
  not translated; `r()` nodes are handled by §5.6.
- **D4.** `zutable`'s design document defines the semantics the
  model follows. Where the model and the executor disagree, that
  document decides which is wrong.
- **D5.** `zuproof` has its own Lean model rather than building on
  lean-linq, whose semantics are SQL's and whose `Query.run` differs
  from `zutable` on NULL order, aggregates and integer arithmetic.
- **D6.** The Lean library lives under `lean/` in the `zuproof`
  repository and is excluded from the R tarball. It may also be
  published on Reservoir.
- **D7.** User translations have three levels, and level 2 is an
  `axiom` in Lean, so `#print axioms` reports it. Level 1 is one too
  since D18.
- **D8.** `float64` is Lean's `Float`. Proofs about `float64` are
  allowed only under a named axiom that reads `float64` operations as
  exact arithmetic, which the report lists. Revised by D13: the model's
  exact reading is generic over an ordered field and instantiated at
  core's `Rat`; real numbers (and `sqrt`, `exp`, `log`, `^`) need the
  opt-in Mathlib package. Reshaped by D16: the axiom is a reading with
  no laws, `ZuProof.float64_exact`.
- **D9.** A Lean toolchain is optional. Without it `zuproof`
  exports Lean sources and nothing else.
- **D10.** Superseded by D12. The RFC named the package `zulean`, after
  the tool it drives, as `zusat` and `zusmt` are.
- **D11.** RFC 0084 is superseded: `zulinq` is not built. Its §6
  analysis and its prior art stay as reference.
- **D12 (Q1).** The package is `zuproof`. Under `lean/`, the Lake
  project is `zuproof` and its library, modules and namespace are
  `ZuProof`, in Lean's UpperCamelCase with `zu` as a word of its own.
  The name says what the package gives rather than which prover gives
  it, and leaves room for a second checker such as `zusmt` (Q2). Renamed
  from `zulean` on 2026-12-10, before any stage began.
- **D13 (Q5).** `ZuProof` depends on Lean core and Plausible, with
  Batteries added only for a lemma core lacks. Mathlib is a separate
  opt-in Lake package pinned to the same Lean tag, for real analysis and
  for hand proofs that want its tactics. Reason: core already has the
  list lemmas (`Nodup`, `Perm`, `sum`, stable `mergeSort`) and tactics
  (`omega`, `decide`, `simp`, `grind`) the model needs, and Plausible
  depends on core alone, while Mathlib costs about 7.5 GB per Lake
  workspace and tens of minutes on a first build. Every finite double is
  rational, so `Rat` is a sound exact reading for `+ - * /`, `ifelse`,
  `sum`, `mean` and comparisons. The spike (roadmap Stage 1) can reopen
  this if the automatic script closes too few claims without Mathlib.
  **Confirmed by the spike, 2026-12-10.** `lean-toolchain` pins
  `leanprover/lean4:v4.36.0`, the newest stable Lean, which Plausible
  also tags; Plausible is pinned to `v4.36.0`. Neither Batteries nor
  Mathlib was needed: every model lemma (`firstKeys` has no duplicates,
  a row's group is never empty) is proven from core's list lemmas, and
  the automatic script closes all eight spike claims (row-level after
  `filter` and after `by`, one row per key on `string` and `int32` keys,
  row counts) with `simp`, `omega` and core's `grind`. `lake build` of a
  one-query project from R (`tools/lake-timing.R`: a Lake package
  requiring ZuProof by path, one query, two claims):

  | Where | Cold | Warm (query edited) | No-op |
  | --- | --- | --- | --- |
  | Mac, Intel i5-8500B, macOS 15.7, R 4.6.2 | 5.3 s | 1.0 s | 0.2 s |
  | CI, `ubuntu-latest`, R 4.6.2, first run | 2.6 s | 0.7 s | 0.2 s |
  | CI, the same commit rerun | 3.6 s | 0.4 s | 0.1 s |

  `lean.yaml` as a whole took 1m13s with no cache (the toolchain
  downloaded, ZuProof, Plausible and the Lean tests built in 9 s) and
  1m01s with a warm cache (`lake build` 0.2 s; most of the rest installs
  R for the timing script).

  Cold is a first build with the toolchain already installed: it
  clones Plausible and compiles ZuProof. The toolchain itself is a
  one-off download, 76 s on the same machine. `float64` claims were not
  tried: they need D8's reading over `Rat` (Stage 5a, D16).
- **D14 (Q6).** `check()` looks for the toolchain in order: the option
  `zuproof.elan_home` or `ZUPROOF_ELAN_HOME`, elan's `ELAN_HOME`,
  `Sys.which("lake")`, `~/.elan/bin` (often not on the `PATH` in GUI
  sessions), then the directory `install_elan()` manages. Not found: it
  stops with install instructions. `install_elan()`, called only by the
  user, downloads a pinned elan release (checksum in the package) into
  `tools::R_user_dir("zuproof", "cache")` with `--no-modify-path`, and
  `uninstall_elan()` removes it. Nothing installs from `check()`, tests
  or examples. `lake` runs with `ELAN_HOME` and `LAKE_CACHE_DIR` set
  through `Sys.setenv()` and restored on exit, since `system2(env = )`
  does not work on Windows. Reason: CRAN policy allows writing to the
  user's files only with their consent, and reticulate, JuliaCall and
  pandoc do the same. Built 2026-12-11 (Stage 4): the pinned release is
  elan v4.4.0, with the SHA-256 of each platform's asset in
  `R/toolchain.R`; `elan-init` runs with `-y --no-modify-path
  --default-toolchain` the release `lean/` pins, so the first `check()`
  downloads nothing more. `~/.elan` is `USERPROFILE` on Windows. There
  `elan-init` is started through `cmd /d /s /c`: R starts a program by
  its 8.3 short name (`ELAN-I~1.EXE`), and elan, which picks its mode
  from the name it was started by, then runs as a proxy.
  `uninstall_elan()` removes `zuproof`'s cache directory when it is left
  empty; R's per-user cache directories above it stay.
- **D15 (Q8).** Claims are plain R, in two layers: a closed set of claim
  forms (`all(p)`, `any(p)`, `!anyDuplicated(k)`, `all_unique(k1, k2)`,
  and the constructors `same()`, `same_total()`), whose arguments are
  `zutable` expressions over the result's columns, typed and evaluated by
  `zutable`. A claim means `isTRUE()` of the form on the result, and the
  Lean statement must say the same (`p r = some true`). So a claim also
  runs on real data, and a counterexample replays through `zutable`.
  The outer `all()` and `any()` are `zuproof`'s, not `zutable`'s
  NA-dropping aggregates; aggregates inside `p` are refused;
  `anyDuplicated()` with a second argument is refused in favour of
  `all_unique()`.
- **D16.** D8 reshaped, 2026-12-11. The `float64` axiom is
  `axiom ZuProof.float64_exact : Float → Rat`, an unknown reading with no
  laws, consistent because `fun _ => 0` satisfies it. Tier 1 translates
  `float64` operations over `Rat`, D13's exact reading, on inputs read
  through it, after first trying the `Float` query as it is, which needs
  no axiom for claims that do not look at values. The report glosses it
  "float64 read as exact rationals: no rounding, NaN or infinities". The
  axiom list is every axiom `#print axioms` prints except `propext`,
  `Classical.choice` and `Quot.sound`, so `sorryAx` and `native_decide`'s
  `*._native.native_decide.ax_*` show. Reason: in Lean v4.36.0 `Float`
  is no longer opaque but a structure over an IEEE model, with
  `+ - * / < ≤ sqrt ofBits` visible to the kernel (only `exp`, `log` and
  `pow` are opaque), so `decide` proves
  `Float.ofInt (2^53) = Float.ofInt (2^53 + 1)`, and any axiom of laws
  (`toRat (ofInt n) = n`, or one for `+`) derives `False`, with
  `#print axioms` listing only that axiom. A Lean test asserts that the
  kernel proves `2^53 + 1 = 2^53` on `Float`, so a law axiom never
  returns. Stage 5a.
- **D17.** 2026-12-11. The Lean definitions `lean_as()` names come from
  a new argument, `check(..., lean = NULL)`: a directory of the user's
  Lean modules, added to the generated Lake project as a `lean_lib` whose
  `srcDir` is that directory. The build output stays in the cache
  project; nothing is written to the user's directory. `lean_as()` stays
  name-only. Stage 7's hand proofs, `Proofs/`, live in the same
  directory. Stage 5b.
- **D18.** 2026-12-11. A level-1 `r()` node is declared with `axiom`,
  not `opaque`, so `#print axioms` names it, and as a function of the
  whole column (of the group's column inside an aggregate), not of a
  row. Reason: `zutable` evaluates `r()` on the whole column, and per
  group inside an aggregate (its `zt_eval_r()`), so a row-wise reading
  proves false claims: `r(seq_along(v), int32)` gives 1, 2, 3 for equal
  `v`. Stage 5b.
- **D19.** 2026-12-11. Tier 2 for a query with a level-1 `r()` node runs
  in R: tables drawn by the same seeded generator, the query run through
  `zutable` with the `r()` node, each result judged with `claim_eval()`
  (D15's `isTRUE()`). The status is `tested`, with the note "tested in
  zutable; r() not modelled". Reason: an axiom has no value to evaluate,
  and an `opaque` evaluates to its `Inhabited` default, so tier 2 in Lean
  would test another query. Stage 5b.
- **D20.** 2026-12-11. A claim whose exact reading needs `sqrt`, `exp`,
  `log` or `^` is refused on that claim: tier 1 is skipped with the
  reason, recorded and printed in the report, and tier 2 still runs.
  `check()` never stops for one claim. `ZuProof.Sample.float64`'s pool
  is widened to `NaN`, both infinities, `-0` and large values, which D16's
  reading leaves to tier 2. Stage 5a.
- **D21.** 2026-12-11. The `lean_as()` differential test runs 10000
  inputs: an edge grid crossed per argument (`NA`, `NaN`, both
  infinities, `±0`, `±1`, the `int32` limits, subnormals, `""`, text
  beyond ASCII) plus random bit patterns, compared bit for bit (all
  `NaN`s equal, `NA` distinct from `NaN`), plus a call on the reversed
  vector to catch a function that is not row-wise. A difference stops
  `check()` with a new `zuproof_translation_error` carrying the first
  differing input and both outputs. For a `float64` signature the Lean
  definition is generic over the number type, so `Float` and `Rat` share
  it. Stage 5b.
- **D22.** 2026-12-11. The `@lean` roxygen tag is dropped from 0.1.0
  and listed under After 0.1.0 in the roadmap. Reason: installed
  packages keep no roxygen comments, and a `lean_as()` call does the
  same job.
- **D23.** 2026-12-11. The design's examples use `ifelse(d > 0, d, 0)`,
  not `pmax(d, 0)`: `pmax()` is not in `zutable`'s vocabulary
  (`zt_plan()` raises `zutable_type_error` for it and for `greatest()`).
  In `zutable` the two agree on `NA` and `NaN`.
- **D24.** 2026-12-11. Stage 5 is split: **Stage 5a, `float64` and
  axioms** (D16, D20, the axiom list and its parser) and **Stage 5b,
  user translations for `r()`** (D17 to D19, D21, the three levels of
  §5.6). The order is 5a, 5b, then Stage 6; 5b precedes Stage 7, which
  reuses D17's directory.
- **D25.** 2026-12-11. `same(q1, q2)` is a refinement: `q2` gives a
  result wherever `q1` does, with the same rows, and where `q1` raises a
  value error nothing is claimed. Tier 2 counts a table where `q1`
  succeeds and `q2` raises as false, and one where `q1` raises as no
  test. Tier 1 conjoins `(run t).isOk → (Other1.run t).isOk` when `q2`'s
  `run` has a check that can fail, and is unchanged otherwise.
  `same_total()` follows the same rule. The counterexample is replayed
  through `zutable`, which shows `q2` raising where `q1` gives a result.
  Reason: before, a table on which either query raised was no test, so
  a rewrite that overflows `int32`, or a join that raises on a second
  match, where the original gives rows was `tested`, and `same()` read
  as "same rows" promised what it did not check. Equivalence is the
  claim both ways. Issue zuproof#26.
- **D26.** 2026-12-11. `check(timeout = 120)` limits each proof or test
  run, in wall-clock seconds, in `lake_run()` through `system2(timeout =
  )`. A proof stopped there is not proven, with the reason "stopped
  after N s", and tier 2 runs; a test stopped there gives `unknown` with
  the reason; the `Claims` or `Diff` build stopped there is a
  `zuproof_lean_error`. The build of the `ZuProof` library, which
  compiles Plausible on a new machine, runs first with no limit, so the
  limit is the same on a cold cache and a warm one. `grind` is left
  unbounded. Reason: a `grind` that case-splits `Float` values ran for
  minutes in Stage 5a, and `check()` waited for it. Issue zuproof#22.
- **D27.** 2026-12-11. Proofs by hand (§5.5, tier 3), decided by the
  maintainer when Stage 7 stopped before it was built (issue zuproof#9):
  1. What a hand proof imports: `check()` also writes
     `Checks/<query>.lean`, which imports `Checks.Q<md5>.Claims`, when the
     query's name is a plain Lean identifier (ASCII letters, digits and
     `_`, from a letter, not a keyword). The md5 directories of §5.8
     stay. A hand proof starts `import Checks.<query>`. Each `check()`
     removes and rewrites the file, so on a file system that does not
     tell case apart it names the query being checked.
  2. How a hand proof names its claim: by description. The claims module
     declares each claim's statement as `<query>.Claim.«<description>»`,
     and the user proves `theorem Proof.«<description>» :
     Claim.«<description>»` in `Proofs/<query>.lean`. A description Lean
     cannot spell in guillemets (a guillemet, a control character) is
     refused by `claim()`, and by `same()` and `same_total()`, whose
     descriptions hold the second query's name, with
     `zuproof_claim_error`.
  3. A hand proof is broken when it no longer proves the current
     statement: its file does not build, or its theorem's type is not
     the statement as generated now. A proof that still checks after the
     query changed proves the new statement, and the claim is `proven`.

  With them, the defaults Stage 7 proposed: `broken` is a fifth status;
  a claim with a hand proof is checked by it before the automatic
  script; a broken one still goes through tier 2, and a counterexample
  makes it `false`; its axioms come from `#print axioms`, `sorryAx`
  included; a `float64` claim's hand proof proves the `Float` statement
  or `Claim.«…».exact`, the exact reading's; a query whose name is not a
  plain identifier (`loss.by.desk`) has no hand proofs in v0.1.0.
  Reason: an MD5 in the import line is hostile to a person writing
  `Proofs/loss_by_desk.lean`, and cannot be known before a `check()`;
  claims numbered by position change number when one is added or
  removed; and noticing a statement that changed while its proof still
  checks would need a fingerprint stored in the user's directory, which
  D17 forbids. Stage 7.
- **D28.** 2026-12-11. The `ZuProof` a release's `check()` requires is
  pinned by commit, not by tag: `rev` in the lakefile is the full SHA of
  a commit of `pedrobtz/zuproof` whose `lean/` is the `lean/` beside the
  R code, and a test compares the two with `git diff` (lean.yaml clones
  the whole history so the commit is there). A change to `lean/` is
  committed first and the pin moved to that commit in a later commit of
  the same pull request; the repository merges with merge commits only,
  so the commit stays reachable from the default branch. Reason: the
  portfolio's rules forbid a stage to tag, and r-universe builds the
  default branch, so a tag made at release would leave every build
  between releases naming the previous model; a commit is as immutable
  as a tag and can name each one. Stage 10.
- **D29.** 2026-12-11. On `Float`, `sum()` and `mean()` of `float64` and
  of `int32` are `opaque` functions of the values
  (`ZuProof.Float64.sum`, `mean`, `sumInt`, `meanInt`), whose code, what
  the goldens and Plausible run, is the row-order sum (and that sum over
  the count). They add no axiom, and the kernel cannot unfold them: a
  proof on `Float` holds for every summation algorithm on every
  platform, and can still use when the result is missing. The exact
  reading (D16) is unchanged. Tier 2 of a query that calls them runs in
  R through `zutable`, as D19's does, noted "tested in zutable; R's
  sum() and mean() not modelled". Reason: R adds in `long double` where
  the platform has one, and `mean()` makes a second pass, so the same
  query gives other bits on another platform
  ([zutable#131](https://github.com/pedrobtz/zutable/issues/131)), and
  tier 2 may find a claim false on one and not on another (`mean(z) ==
  sum(z) / count(z)` is false on `c(2, 0, 0)` without a long double, as
  on arm64 macOS, and holds on the random tables with one); a hand
  proof showed `mean(z) == sum(z) / count(z)` of the model, which
  `zutable` violates, and Lean's tier 2 tested the model's arithmetic,
  not R's (issue zuproof#35). Modelling R's algorithm would tie the model to one
  platform. The goldens compare the code with `zutable` within their
  tolerance; where a partial sum overflows (`c(1e308, 1e308, -1e308)`:
  `Inf` in the model, `1e308` on x86_64) they differ, which no proof can
  use, and the goldens draw moderate values. Stage 11.
- **D30.** 2026-12-11. A level-1 `r()` node is one axiom per call, keyed
  on its position in the plan, not on its code: two calls of the same
  code are two axioms. Inside an aggregate the axiom takes the group's
  key too, `κ -> List (Option A1) -> ... -> List (Option T)`, a
  `float64` key as `Zt.key64` on `Float`; in `having` the key is read off
  the group's result row. No purity detection. Reason: R code may give
  each call its own values (a counter, a random draw), and a group's rows
  alone need not decide its values, so one axiom per code proved that
  two such calls agree, which `zutable` does not give (issue zuproof#42); whether
  R code is pure cannot be decided from it. Stage 11.
- **D31.** 2026-12-11. Tier 2 runs after a proof on the exact reading. A
  counterexample `zutable` replays as one makes the claim `false`, noted
  "proven on the exact reading only"; otherwise it stays `proven`, with
  what tier 2 found printed under its axioms. No new status. Reason: the
  exact reading leaves out rounding, `NaN` and the infinities, which
  `zutable` computes: `y - x == 1` for `y = x + 1` is proven on the
  rationals and false at `x = 1e17` (issue zuproof#58). Stage 11.
- **D32.** 2026-12-11. A bare name in a claim must be a column of the
  result, in an assumption of the input, else `zuproof_claim_error`. A
  variable of the session is written `..x`, as in `zutable`: `claim()`
  and `assume()` read it once, when called, in the caller's environment,
  and the report prints its value under the claim. Reason: `zutable`
  reads a name that is not a column as the caller's variable, so a
  claim's meaning depended on the session at `check()` time, and a
  misspelled column became a constant (issue zuproof#61). Stage 11.
- **D33.** 2026-12-11. `upper()` and `lower()` map ASCII letters as
  before, and any other character through an `opaque` `Char → Char`
  (`ZuProof.Zt.localeUpper`, `localeLower`), whose code leaves it as it
  is; no axiom. A proof holds under every locale, and `decide` still
  closes a claim about an ASCII constant. Reason: `zutable` maps
  characters beyond ASCII as the locale does (`zutable` D45), and the
  model's `Char.toUpper` let a proof show that `upper()` leaves `é` as it
  is (issue zuproof#60). `zutable`'s side, ASCII mapped the same in every
  locale, is [zutable#130](https://github.com/pedrobtz/zutable/issues/130).
  Stage 11.
- **D34.** 2026-12-11. The user's Lean, the modules of `check(lean = )`
  and the hand proofs under `Proofs/`, is untrusted input, as §5.7
  promises. The modules `check()` generates (`Query`, `Claims`, `Diff`,
  the proof, lift, test and sample modules) import none of the user's
  unless the query has a `lean_as()` node, whose definition is there;
  only the hand proofs' file imports what it chooses. Reason: a module of
  the user's imported into `Query` changed what the claims meant (an
  instance of `<` on `Int` that holds for every pair made a false claim
  `proven by hand` and fooled Plausible into `tested`, issue zuproof#37). The
  `lean_as()` case remains, §6. Stage 11.
- **D35.** 2026-12-11. Every verdict on a proof comes from Lean's kernel
  through `zuproof_kernel`, an executable of zuproof's Lean package
  (`lean/ZuProof/Kernel.lean`, built with `ZuProof` before any limit
  applies), never from a message a Lean file prints. It imports the
  modules `check()` built with `importModules` and no environment
  extension, so no code of theirs runs, and answers requests read from a
  file: `hand` (the kernel adds `Claim.«…» := Proof.«…»`, or the exact
  reading's, and says which, or why not), `lift` (a hand proof on the
  exact reading applied to `LiftN`'s theorem), `axioms`
  (`Lean.collectAxioms` of a theorem) and `module` (whether the
  environment imports a module). Names travel as the hex of their UTF-8
  bytes, per component, both ways, and `check()` reads only its
  `#zuproof` lines, strictly: a status per request in order, `done`
  last, else `zuproof_lean_error`. A run past the time limit leaves the
  proofs it was asked about unproven, `stopped` (D26). It replaces the
  probe `ZuProof.Hand`, the `HandN` and `HandExactN` modules and the
  reading of `#print axioms` (`axioms_read()`, D16, D27, Stage 5a); the
  report's order is still `#print axioms`'s, by name. Reason: a file can
  redefine `#print axioms` with a macro to print "does not depend on any
  axioms", and can rewrite the per-module summaries of axioms Lean
  v4.36.0 stores in each `.olean`, which `#print axioms` and
  `collectAxioms` read for imported constants, with no option a proof
  could be refused for (issue zuproof#38). With no extension loaded,
  `collectAxioms` walks every declaration a theorem reaches. Stage 11.
- **D36.** 2026-12-11. Before a proof that rests on the user's modules
  counts, `lake env leanchecker`, which Lean ships, replays them through
  the kernel: for a hand proof, the modules its file's environment
  imports, itself included; for a proof by the script, the `lean_as()`
  modules the query imports. One run of all of them, under the time
  limit, then one per module when it fails, to say which; its exit status
  alone is read. A module the kernel refuses breaks the hand proof
  (`reason` `"kernel"`, `modules`), and a `lean_as()` module refused
  under a proof by the script stops `check()` with `zuproof_lean_error`.
  Reason: `zuproof_kernel` trusts the declarations it imports, as Lean
  does, and a module can add one the kernel never checked
  (`debug.skipKernelTC`, or `addDecl` from `run_cmd`), issue zuproof#38. About
  2 s a run. Stage 11.
- **D37.** 2026-12-11. A proof, by hand or by the script, counts only on
  the axioms Lean's own (`propext`, `Classical.choice`, `Quot.sound`),
  `ZuProof.float64_exact` and the query's own: each level-1 node's,
  `<query>.r<k>` and `<query>.Exact.r<k>`, and each `lean_as()` node's
  `<query>.R.<f>_eq`, compared by name component. Any other axiom
  (`sorryAx`, the `*._native.native_decide.ax_*` axioms of
  `native_decide`, an `axiom` of the user's) breaks a hand proof
  (`reason` `"axioms"`, the axioms in `hand$axioms`) and leaves a proof by
  the script unproven (`unaccepted`); tier 2 runs either way, and the
  exact reading is not tried after a `Float` proof that built. Reason:
  `proven` must mean that Lean proved the claim from axioms `zuproof`
  stands behind; with `sorryAx` or an axiom of the user's, any statement
  has a proof (issue zuproof#59). Stage 11.
- **D38.** 2026-12-23. A `date` holds the days within `2^31 - 2` of
  1970-01-01 (`ZuProof.dateMin`, `dateMax`), as `zutable` does from its
  D66 (zutable#128), which refuses an infinite or farther date on entry.
  `date + int32`, `int32 + date`, `date - int32` and `date_trunc()` of a
  year, quarter, month or week whose result leaves the range are a value
  error, the model's `Failure.dateRange`, checked per step with
  `Zt.dateFail` as `int32` overflow is. The differential test's date
  edges are the two limits, and its random dates lie between them; a date
  constant beyond them is refused (`zuproof_plan_error`). `year()` needs no
  `int32` check: within the range it lies between -5877641 and 5881580.
  Reason: claims hold for every input `zutable` accepts (§6), and before
  zutable#128 it accepted `as.Date(Inf)`, on which `d + 1L` and `d - d`
  give what the model cannot (issue zuproof#36). Stage 11.

## 12. Open questions

- **Q1.** Decided: D12.
- **Q2.** Should `zusmt` be a second checker, for claims in linear
  integer arithmetic, with no toolchain to install?
- **Q3.** Should the Lean names of vocabulary entries live in
  `zutable`'s `zt_vocab`, next to the SQL spellings, or stay in
  `zuproof`?
- **Q4.** Should `assume()` emit a runtime check into the query, so a
  hypothesis that fails on real data stops the computation?
- **Q5.** Decided: D13.
- **Q6.** Decided: D14.
- **Q7.** Lineage: prove that each output column depends only on the
  input columns `zutable`'s lineage record names?
- **Q8.** Decided: D15.

## 13. Sources and verification

- `pedrobtz/zutable` at `0b43c1c`, files listed in the header.
- RFC 0084 on `main` at `14c7512`.
- Charon and Aeneas: <https://github.com/AeneasVerif/aeneas>
- Hax: <https://github.com/cryspen/hax>
- gnark-lean-extractor:
  <https://github.com/Lightprotocol/gnark-lean-extractor>
- leanfran: <https://docs.rs/crate/leanfran/0.6.0>
- lean-linq: <https://github.com/palladin/lean-linq>
- Cosette: <https://cosette.cs.washington.edu>
- Ricciotti and Cheney, *A Formalization of SQL with Nulls*:
  <https://arxiv.org/abs/2003.11331>
- Query.jl standalone commands:
  <https://www.queryverse.org/Query.jl/stable/standalonequerycommands/>
- Plausible: <https://github.com/leanprover-community/plausible>
- Checked by the spike (Stage 1, 2026-12-10): Plausible builds on Lean
  v4.36.0, the version `zuproof` pins, and how long `lake build` takes
  for a one-query project (D13). Batteries was not needed.
