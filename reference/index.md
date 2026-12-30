# Package index

## Tables

- [`zutable()`](https://pedrobtz.github.io/zutable/reference/zutable.md)
  [`as_zutable()`](https://pedrobtz.github.io/zutable/reference/zutable.md)
  [`is_zutable()`](https://pedrobtz.github.io/zutable/reference/zutable.md)
  : Create a typed table
- [`zutable_info()`](https://pedrobtz.github.io/zutable/reference/zutable_info.md)
  : Information about the zutable build
- [`schema()`](https://pedrobtz.github.io/zutable/reference/schema.md)
  [`field()`](https://pedrobtz.github.io/zutable/reference/schema.md)
  [`not_null()`](https://pedrobtz.github.io/zutable/reference/schema.md)
  : Fields and schemas
- [`conform()`](https://pedrobtz.github.io/zutable/reference/conform.md)
  [`metadata()`](https://pedrobtz.github.io/zutable/reference/conform.md)
  : Check a table against a schema
- [`na()`](https://pedrobtz.github.io/zutable/reference/na.md) : A typed
  missing value
- [`rbind(`*`<zutable>`*`)`](https://pedrobtz.github.io/zutable/reference/rbind.zutable.md)
  : Bind the rows of zutables
- [`register_extension_type()`](https://pedrobtz.github.io/zutable/reference/register_extension_type.md)
  : Register an R vector class as an extension type

## Queries and updates

- [`` `[`( ``*`<zutable>`*`)`](https://pedrobtz.github.io/zutable/reference/zutable-bracket.md)
  : Query a zutable with SQL's clauses
- [`` `$<-`( ``*`<zutable>`*`)`](https://pedrobtz.github.io/zutable/reference/zutable-indexing.md)
  [`` `[[<-`( ``*`<zutable>`*`)`](https://pedrobtz.github.io/zutable/reference/zutable-indexing.md)
  [`` `is.na<-`( ``*`<zutable>`*`)`](https://pedrobtz.github.io/zutable/reference/zutable-indexing.md)
  [`` `[<-`( ``*`<zutable>`*`)`](https://pedrobtz.github.io/zutable/reference/zutable-indexing.md)
  : Replace values in a zutable
- [`copy()`](https://pedrobtz.github.io/zutable/reference/zutable-update.md)
  [`freeze()`](https://pedrobtz.github.io/zutable/reference/zutable-update.md)
  [`is_frozen()`](https://pedrobtz.github.io/zutable/reference/zutable-update.md)
  : Update columns in place
- [`vocabulary`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  [`r`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  [`cast`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  [`case`](https://pedrobtz.github.io/zutable/reference/vocabulary.md) :
  The expression vocabulary
- [`join()`](https://pedrobtz.github.io/zutable/reference/join.md) :
  Join two tables
- [`explain()`](https://pedrobtz.github.io/zutable/reference/explain.md)
  : Explain how a table is computed
- [`zt_plan()`](https://pedrobtz.github.io/zutable/reference/zt_plan.md)
  : The typed plan of a query

## Kernel

- [`grp()`](https://pedrobtz.github.io/zutable/reference/grp.md) : Group
  rows by keys
- [`grp_join()`](https://pedrobtz.github.io/zutable/reference/grp_join.md)
  [`grp_match()`](https://pedrobtz.github.io/zutable/reference/grp_join.md)
  : Join keys as index pairs
- [`grp_reduce()`](https://pedrobtz.github.io/zutable/reference/grp_reduce.md)
  : Reduce values by group
- [`key_order()`](https://pedrobtz.github.io/zutable/reference/key_order.md)
  [`key_rank()`](https://pedrobtz.github.io/zutable/reference/key_order.md)
  : Order and rank rows by keys
- [`key_sort()`](https://pedrobtz.github.io/zutable/reference/key_sort.md)
  : Sort values

## Proofs

Translate a query into Lean 4 and check what is claimed of its result
(joined from zuproof).

- [`lean_source()`](https://pedrobtz.github.io/zutable/reference/lean_source.md)
  : The Lean source of a query
- [`proof_claim()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md)
  [`proof_assume()`](https://pedrobtz.github.io/zutable/reference/proof_claim.md)
  : State a property of a query
- [`proof_same()`](https://pedrobtz.github.io/zutable/reference/proof_same.md)
  [`proof_same_total()`](https://pedrobtz.github.io/zutable/reference/proof_same.md)
  : State that two queries give the same result
- [`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
  : Check the claims about a query in Lean
- [`lean_as()`](https://pedrobtz.github.io/zutable/reference/lean_as.md)
  : Say which Lean definition an R function computes
- [`install_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md)
  [`uninstall_elan()`](https://pedrobtz.github.io/zutable/reference/install_elan.md)
  : Install and remove the Lean toolchain zuproof manages
