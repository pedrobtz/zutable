# Say which Lean definition an R function computes

A query's
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md) node
calls R code that `zutable`'s vocabulary does not cover. `lean_as()`
says that the R function `f` computes the Lean definition `name`, which
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
reads from the directory of Lean modules it is given as `lean`. A claim
about the query can then be proven with that definition in place of `f`.

## Usage

``` r
lean_as(f, name, type)
```

## Arguments

- f:

  The R function, passed by its name, as the query's
  [`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md)
  nodes call it.

- name:

  The Lean definition's full name, such as `"Risk.loss"`: one string,
  Lean identifiers of ASCII letters, digits, `_` and `'`, joined by
  dots, none of them `_` alone, which Lean reads as a hole.

- type:

  The signature, not evaluated: the result type called on the argument
  types, as `float64(float64, int32)`, among `bool`, `int32`, `float64`,
  `string` and `date`.

## Value

The recorded translation, invisibly. A second `lean_as()` for the same
function name replaces the first.

## Details

The proof rests on the translation, so it is an axiom in Lean,
`<query>.R.<f>_eq`, and the report lists it beside each proof that uses
it. Before any proof,
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
tests it: Lean evaluates the definition on 10000 inputs, an edge grid
(`NA`, `NaN`, both infinities, both zeros, `±1`, the `int32` limits,
subnormals, the empty string and text beyond ASCII, crossed between the
arguments) and then random bit patterns, and `f` runs on the same inputs
through `zutable`'s own
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md),
once in order and once reversed, to catch a function that is not
row-wise. The outputs are compared bit for bit: every `NaN` equals every
other, `NA` is not `NaN`, and `-0` is not `0`. A difference stops
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
with an error of class `zutable_proof_translation_error`, which names
the first input that differs and both outputs.

## How an r() node is read

[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
and
[`lean_source()`](https://pedrobtz.github.io/zutable/reference/lean_source.md)
read an
[`r()`](https://pedrobtz.github.io/zutable/reference/vocabulary.md) node
`r(g(a1, a2), type)` in one of three ways (design §5.6):

1.  **Opaque.** By default, the node is an axiom: a function of the
    whole columns it names, of the step's input or, inside an aggregate,
    of the group's rows and key, as `zutable` evaluates it. Each call is
    its own axiom, so two calls of the same R code need not agree. A
    claim that does not depend on its values (one row per key) can still
    be proven. Claims are tested in `zutable` itself, on random tables,
    since Lean cannot evaluate an axiom.

2.  **Translated.** `g` is the function `lean_as()` was given, by name,
    and each argument is a column of the type the signature says: the
    node is the Lean definition, row by row.

3.  **Derived.** `g`'s body is one expression of `zutable`'s vocabulary,
    as in `function(x, y) ifelse(y - x > 0, y - x, 0)`: it is translated
    as if the query held it, and tested on 10000 inputs as a translation
    is, since R's own functions are not `zutable`'s
    (\`.Machine\$integer.max

    - 1L`is`NA`in R and an error in`zutable\`).

## The Lean definition

It takes one `Option` per argument and gives an `Option` (`none` is
`NA`), of the Lean types of the Lean model: `Int` for `int32`, `String`,
`Bool`, `ZuProof.Date`, and for `float64` a type `phi` the definition is
generic over, as `{phi : Type} [ZuProof.F64 phi]`:
[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md)
uses it at `Float`, what R computes, and at `Rat`, the exact reading its
proofs of `float64` values use.

## See also

[`proof_check()`](https://pedrobtz.github.io/zutable/reference/proof_check.md),
whose `lean` argument is the directory with the definition.

## Examples

``` r
loss <- function(base, stress) ifelse(stress - base > 0, stress - base, 0)
lean_as(loss, "Risk.loss", type = float64(float64, float64))
```
