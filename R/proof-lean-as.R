# User translations of R functions (design §5.6, D7, D17, D21): lean_as()
# and its registry, by the R function's name, until proof_check() reads them.

lean_as_registry <- new.env(parent = emptyenv())

# The number of inputs the differential test of a translation runs (D21).
lean_as_inputs <- 10000L

#' Say which Lean definition an R function computes
#'
#' A query's `r()` node calls R code that `zutable`'s vocabulary does not
#' cover. `lean_as()` says that the R function `f` computes the Lean
#' definition `name`, which [proof_check()] reads from the directory of Lean
#' modules it is given as `lean`. A claim about the query can then be
#' proven with that definition in place of `f`.
#'
#' The proof rests on the translation, so it is an axiom in Lean,
#' `<query>.R.<f>_eq`, and the report lists it beside each proof that uses
#' it. Before any proof, [proof_check()] tests it: Lean evaluates the definition
#' on 10000 inputs, an edge grid (`NA`, `NaN`, both infinities, both zeros,
#' `±1`, the `int32` limits, subnormals, the empty string and text beyond
#' ASCII, crossed between the arguments) and then random bit patterns, and
#' `f` runs on the same inputs through `zutable`'s own `r()`, once in order
#' and once reversed, to catch a function that is not row-wise. The outputs
#' are compared bit for bit: every `NaN` equals every other, `NA` is not
#' `NaN`, and `-0` is not `0`. A difference stops [proof_check()] with an error
#' of class `zutable_proof_translation_error`, which names the first input that
#' differs and both outputs.
#'
#' @section How an r() node is read:
#' [proof_check()] and [lean_source()] read an `r()` node `r(g(a1, a2), type)`
#' in one of three ways (design §5.6):
#'
#' 1. **Opaque.** By default, the node is an axiom: a function of the
#'    whole columns it names, of the step's input or, inside an aggregate,
#'    of the group's rows and key, as `zutable` evaluates it. Each call is
#'    its own axiom, so two calls of the same R code need not agree. A
#'    claim that does not depend on its values (one row per key) can still
#'    be proven. Claims are tested in `zutable` itself, on random tables,
#'    since Lean cannot evaluate an axiom.
#' 2. **Translated.** `g` is the function `lean_as()` was given, by name,
#'    and each argument is a column of the type the signature says: the
#'    node is the Lean definition, row by row.
#' 3. **Derived.** `g`'s body is one expression of `zutable`'s vocabulary,
#'    as in `function(x, y) ifelse(y - x > 0, y - x, 0)`: it is translated
#'    as if the query held it, and tested on 10000 inputs as a translation
#'    is, since R's own functions are not `zutable`'s (`.Machine$integer.max
#'    + 1L` is `NA` in R and an error in `zutable`).
#'
#' @section The Lean definition:
#' It takes one `Option` per argument and gives an `Option` (`none` is
#' `NA`), of the Lean types of the Lean model: `Int` for `int32`, `String`,
#' `Bool`, `ZuProof.Date`, and for `float64` a type `phi` the definition is
#' generic over, as `{phi : Type} [ZuProof.F64 phi]`: [proof_check()] uses it at
#' `Float`, what R computes, and at `Rat`, the exact reading its proofs of
#' `float64` values use.
#'
#' @param f The R function, passed by its name, as the query's `r()` nodes
#'   call it.
#' @param name The Lean definition's full name, such as `"Risk.loss"`: one
#'   string, Lean identifiers of ASCII letters, digits, `_` and `'`, joined
#'   by dots, none of them `_` alone, which Lean reads as a hole.
#' @param type The signature, not evaluated: the result type called on the
#'   argument types, as `float64(float64, int32)`, among `bool`, `int32`,
#'   `float64`, `string` and `date`.
#' @return The recorded translation, invisibly. A second `lean_as()` for
#'   the same function name replaces the first.
#' @seealso [proof_check()], whose `lean` argument is the directory with the
#'   definition.
#' @export
#' @examples
#' loss <- function(base, stress) ifelse(stress - base > 0, stress - base, 0)
#' lean_as(loss, "Risk.loss", type = float64(float64, float64))
lean_as <- function(f, name, type) {
  call <- sys.call()
  fn <- lean_as_fn_name(substitute(f), call)
  if (!is.function(f)) {
    zt_proof_abort(
      "type",
      sprintf("`f` is a function; `%s` is not one", fn),
      .call = call
    )
  }
  if (!lean_as_name_ok(name)) {
    zt_proof_abort(
      "type",
      paste(
        "`name` is a Lean definition's full name: one string of ASCII",
        "identifiers joined by dots, as \"Risk.loss\""
      ),
      .call = call
    )
  }
  sig <- lean_as_signature(substitute(type), call)
  rec <- structure(
    list(
      fn = fn,
      f = f,
      definition = name,
      args = sig$args,
      result = sig$result
    ),
    class = "zutable_proof_lean_as"
  )
  assign(fn, rec, envir = lean_as_registry)
  invisible(rec)
}

#' @export
print.zutable_proof_lean_as <- function(x, ...) {
  cat(sprintf(
    "<zutable proof translation> R's `%s` is the Lean definition %s, %s(%s)\n",
    x$fn,
    x$definition,
    x$result,
    paste(x$args, collapse = ", ")
  ))
  invisible(x)
}

# The name a function is passed by: a symbol, or the name after `pkg::`.
lean_as_fn_name <- function(expr, call) {
  if (
    is.call(expr) &&
      length(expr) == 3L &&
      (identical(expr[[1L]], as.name("::")) ||
        identical(expr[[1L]], as.name(":::")))
  ) {
    expr <- expr[[3L]]
  }
  if (!is.symbol(expr)) {
    zt_proof_abort(
      "type",
      paste(
        "`f` is a function passed by its name, as in lean_as(loss, ...):",
        "an r() node calls it by that name"
      ),
      .call = call
    )
  }
  enc2utf8(as.character(expr))
}

# Whether `x` is a Lean full name zuproof writes as it is: ASCII
# identifiers, none a keyword or `_` (a hole), joined by dots.
lean_as_name_ok <- function(x) {
  if (!is.character(x) || length(x) != 1L || is.na(x)) {
    return(FALSE)
  }
  parts <- strsplit(x, ".", fixed = TRUE)[[1L]]
  length(parts) > 0L &&
    !endsWith(x, ".") &&
    all(grepl("^[A-Za-z_][A-Za-z0-9_']*$", parts)) &&
    !any(parts == "_") &&
    !any(parts %in% lean_tokens)
}

# The signature `type` (an unevaluated call): list(args, result), zutable
# type names of the model.
lean_as_signature <- function(expr, call) {
  types <- names(lean_types)
  refuse <- function() {
    zt_proof_abort(
      "type",
      sprintf(
        paste(
          "`type` is a signature, the result type called on the argument",
          "types, as float64(float64, int32), among %s; this is `%s`"
        ),
        paste(types, collapse = ", "),
        paste(deparse(expr, width.cutoff = 500L), collapse = " ")
      ),
      .call = call
    )
  }
  if (!is.call(expr) || !is.symbol(expr[[1L]])) {
    refuse()
  }
  result <- as.character(expr[[1L]])
  args <- as.list(expr)[-1L]
  if (!result %in% types || !length(args) || !is.null(names(args))) {
    refuse()
  }
  ok <- vapply(args, function(a) is.symbol(a) && as.character(a) %in% types, NA)
  if (!all(ok)) {
    refuse()
  }
  list(args = vapply(args, as.character, ""), result = result)
}

# The translation recorded for the function named `fn`, or NULL.
lean_as_of <- function(fn) {
  lean_as_registry[[fn]]
}

# Forgets every translation (or those of `fn`): for the tests.
lean_as_clear <- function(fn = NULL) {
  names <- if (is.null(fn)) ls(lean_as_registry, all.names = TRUE) else fn
  rm(
    list = intersect(names, ls(lean_as_registry, all.names = TRUE)),
    envir = lean_as_registry
  )
  invisible()
}
