# The typed plan of a query

`zt_plan()` returns the plan of a query as a list: its steps in order,
each with the typed expressions it evaluates, by their names in the
[vocabulary](https://pedrobtz.github.io/zutable/reference/vocabulary.md),
and the schema of its result. The plan is built from the schemas of the
query's inputs alone, before any data exists, so it is the plan the
query has on every table of those schemas. The list is a copy in a
documented shape with a version, so that a program reading it can refuse
a shape it does not know.
[`explain()`](https://pedrobtz.github.io/zutable/reference/explain.md)
prints the plan that made a table; `zt_plan()` returns the plan a query
will have.

## Usage

``` r
zt_plan(x, schema)
```

## Arguments

- x:

  The query: a function of its input tables, made of brackets and
  [`join()`](https://pedrobtz.github.io/zutable/reference/join.md).

- schema:

  The schema of the input, from
  [`schema()`](https://pedrobtz.github.io/zutable/reference/schema.md),
  for a query of one table; for several, a list of schemas named by the
  function's arguments.

## Value

A list of `version` and `nodes`, as described above.

## The query

A query is a function whose arguments are its input tables, made of
brackets and
[`join()`](https://pedrobtz.github.io/zutable/reference/join.md):
`function(x) x[a > 1, .(a, b)]`, or
`function(x, y) join(x, y, on = id)[, .(id, total = px * qty)]`.
`zt_plan()` calls it once, with a table of no rows for each input, and
records what it does. No clause is evaluated: each is typed and planned,
and an
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
expression is not run.

Anything else done to a table is refused as a `zutable_syntax_error`: a
value form such as `x[1:2, ]`, an update, a replacement such as
`x$a <- 1`, a block in `select`, a base function such as
[`head()`](https://rdrr.io/r/utils/head.html) or
[`rbind()`](https://rdrr.io/r/base/cbind.html), a table that is not one
of the inputs, or a result that is not a table. A function whose
brackets depend on its data, as in `if (nrow(x)) ...`, is planned as it
runs on no rows.

## The plan

The plan is a list of two elements:

- `version`, the integer `1L`. The version changes when an element is
  removed, renamed or given another meaning, or when a node or an
  expression of a new kind can occur.

- `nodes`, a list of nodes in which each node comes after the nodes it
  reads. The last is the query's result.

Every node is a list of

- `id`, its position in `nodes`;

- `kind`, one of the kinds below;

- `inputs`, the ids of the nodes it reads: none for `input`, two for
  `join` (`x`, then `y`) and one for the others;

- `schema`, the schema of its result: a list with one element per
  column, in order and named by the columns, each a list of `name`,
  `type` and `nullable` (whether the column may hold a missing value);

and the fields of its kind:

- `input`: an input table; `name` is the argument it is passed as. An
  input read twice is one node.

- `filter`: the rows for which `predicate`, a `bool` expression, is
  `TRUE` (`where`).

- `project`: one row per row of its input; `exprs`, a list named by the
  result's columns, gives each one (`select`).

- `aggregate`: one row per group of the keys `by`, a list of expressions
  named by the key columns (empty for a one-row summary); `aggregates`,
  named likewise, gives the other columns, each an expression of
  aggregates and keys. `having`, a `bool` expression or `NULL`, keeps
  the groups for which it is `TRUE`. The keys come first in the result.

- `distinct`: one of each distinct row.

- `sort`: the rows in the order of `keys`, a list of keys, each a list
  of `expr`, an expression, and `desc`, `TRUE` for a descending key.

- `limit`: the first `n` rows, `n` a double.

- `join`:
  [`join()`](https://pedrobtz.github.io/zutable/reference/join.md) of
  its two inputs. `on` is a list of `x` and `y`, the key columns of
  each, paired by position; `how`, `multiple`, `na_equal` and `suffix`
  are [`join()`](https://pedrobtz.github.io/zutable/reference/join.md)'s
  arguments.

Row order follows the design's rules: kept by every node but `sort`,
which is stable with missing values last, and `aggregate`, whose groups
come in order of first appearance.

## Expressions

An expression is a list of `kind`, the fields of its kind, then `type`
and `nullable`, those of its value:

- `column`: the column `name` of the result of node `input`, an id. That
  node is the input of the node holding the expression, except that
  `having` reads a column outside its aggregates' arguments from the
  aggregate's own result (the aggregate's node), and a `sort` reads a
  column a `project` left out from the project's input.

- `literal`: the constant `value`, an R vector of the type. The set of
  `%in%` is one literal of several values.

- `call`: the vocabulary function `fn`, by its name in
  [vocabulary](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  (`+`, `sum`, `case`, `cast`, ...), applied to `args`, a list of
  expressions. A `case` call's `args` are its conditions, then their
  values, then the default, and its `conditions` counts the conditions.
  A `cast` call's target type is its `type`.

- `window`: `over()`, the call `aggregate` computed over the rows that
  share the values of `by`, a list of expressions, and given to each of
  them.

- `r`: the
  [`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  escape: `expr`, the R expression unevaluated, and `columns`, the names
  of the input columns it mentions. Its value is opaque to the plan.

## Types

A type is a list whose `id` is a type's name in
[`schema()`](https://pedrobtz.github.io/zutable/reference/schema.md),
followed by the parameters its kind takes: `unit` and `tz` (`NULL` for a
time without a zone) for `timestamp`, `precision` and `scale` for
`decimal`, `levels` for `enum`, `value`, the element type, for `list`,
`fields`, in the shape of a node's `schema`, for `struct`, `class` for
`r_class`, and `name` and `storage`, its storage type, for `extension`.
Types that another package holds, such as `int64`, need it installed to
be planned, as they do to be used.

## See also

[`explain()`](https://pedrobtz.github.io/zutable/reference/explain.md)
for the plan that made a table.

## Examples

``` r
q <- function(x) x[px > 10, .(id, notional = px * qty), order = desc(notional)]
p <- zt_plan(q, schema(id = not_null(int32), px = float64, qty = int32))
p$version
#> [1] 1
vapply(p$nodes, function(n) n$kind, "")
#> [1] "input"   "filter"  "project" "sort"   
p$nodes[[3]]$exprs$notional$fn
#> [1] "*"

orders <- schema(id = int32, customer = int32)
people <- schema(customer_id = int32, name = string)
q2 <- function(o, p) join(o, p, on = .(customer == customer_id))[, .(id, name)]
p2 <- zt_plan(q2, list(o = orders, p = people))
p2$nodes[[3]][c("kind", "inputs", "on", "how")]
#> $kind
#> [1] "join"
#> 
#> $inputs
#> [1] 1 2
#> 
#> $on
#> $on$x
#> [1] "customer"
#> 
#> $on$y
#> [1] "customer_id"
#> 
#> 
#> $how
#> [1] "inner"
#> 
```
