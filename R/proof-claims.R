# Claims and assumptions (design §5.4, D15): what the user states about a
# query, recorded by query name until proof_check() reads them.

claims_registry <- new.env(parent = emptyenv())

#' State a property of a query
#'
#' `proof_claim()` records a property of the result of the query `q`, which
#' [proof_check()] states as a Lean theorem and tries to prove. `proof_assume()` records
#' a property of the query's input, which every claim about `q` takes as a
#' hypothesis.
#'
#' Both are recorded under the name `q` is passed by, for the session:
#' `proof_check(q, ...)` reads the claims recorded under the same name. A claim
#' with the description of an earlier one about the same query replaces it,
#' and so does an assumption with the same expression, so a script can be
#' run again.
#'
#' @section Claim forms:
#' A claim is one of these forms, whose arguments are `zutable` expressions
#' over the columns of the result (for `proof_assume()`, of the input), typed and
#' evaluated by `zutable` as a `select` would evaluate them:
#'
#' * `all(p)`: `p` is `TRUE` on every row: not `FALSE`, and not `NA`;
#' * `any(p)`: `p` is `TRUE` on at least one row;
#' * `!anyDuplicated(k)`: no two rows have the same key `k`, `NA` equal to
#'   `NA`, as base R counts duplicates;
#' * `all_unique(k1, k2, ...)`: no two rows have the same keys.
#'
#' A claim means [isTRUE()] of the form on the result, with base R's
#' `all()`, `any()` and `anyDuplicated()`, not `zutable`'s aggregates, so
#' it can also be evaluated on real data. A row on which `zutable` would
#' raise a value error evaluating an argument (an `int32` out of range)
#' makes the claim false. The Lean statement says exactly that, for every
#' input table of the schema [proof_check()] is given.
#'
#' An assumption is about the input of a query of one input table:
#' `proof_assume()` on a query of several, such as a [zutable::join()] of two
#' tables, is refused with an error of class `zutable_proof_unsupported_error`.
#'
#' @section Names:
#' A bare name in a claim is a column of the result (for `proof_assume()`, of the
#' input). A variable of your session is written `..x`, as in `zutable`:
#' `proof_claim()` and `proof_assume()` read `x` once, when they are called, in the
#' environment they are called from, and [proof_check()]'s report prints its
#' value under the claim. So a claim means the same in every session, and a
#' misspelled column is an error rather than a variable. `Inf` and `NaN` are
#' the numbers.
#'
#' Refused, with an error of class `zutable_proof_claim_error`: any other form,
#' an aggregate (`sum()`, `count()`, ...) inside an argument,
#' `anyDuplicated()` with a second argument, for which `all_unique()` is
#' the form, a bare name that is not a column (when [proof_check()] types the
#' claim), and `..x` where there is no variable `x`.
#'
#' @param q The query: a function of its input tables, passed by its name,
#'   as [proof_check()] will be given it.
#' @param description What the claim says, in words: one string, which
#'   names the claim in the report, and its statement in Lean,
#'   `Claim.«description»`, which a proof by hand proves (see [proof_check()]).
#'   So it holds no guillemet (`«` or `»`) and no control character, such
#'   as a newline or a tab: one that does is refused with an error of class
#'   `zutable_proof_claim_error`.
#' @param expr The claim (for `proof_assume()`, the assumption): one of the forms
#'   above, not evaluated.
#' @return The recorded claim or assumption, invisibly.
#' @seealso [proof_check()], which checks the claims.
#' @export
#' @examples
#' library(zutable)
#' by_desk <- function(positions) {
#'   positions[pnl > 0L, .(total = sum(pnl), n = count()), by = desk]
#' }
#' proof_claim(by_desk, "one row per desk", !anyDuplicated(desk))
#' proof_claim(by_desk, "every desk has a position", all(n >= 1L))
#' proof_assume(by_desk, all(!is.na(desk)))
#' # A variable of the session, read now.
#' lo <- 0L
#' proof_claim(by_desk, "totals above the floor", all(total > ..lo))
proof_claim <- function(q, description, expr) {
  call <- sys.call()
  name <- query_name(substitute(q), call)
  claim_check_query(q, call)
  lean_check_query_name(name, call)
  if (
    !is.character(description) ||
      length(description) != 1L ||
      is.na(description) ||
      !nzchar(description)
  ) {
    zt_proof_abort(
      "type",
      "`description` is one string that is not empty or NA",
      .call = call
    )
  }
  description <- enc2utf8(description)
  # It names the claim's statement in Lean, for a hand proof (D27).
  hand_name(description, call)
  expr <- substitute(expr)
  cl <- claim_new(name, description, expr, parent.frame(), call)
  claims_store(name, "claims", cl)
  invisible(cl)
}

#' @rdname proof_claim
#' @export
proof_assume <- function(q, expr) {
  call <- sys.call()
  name <- query_name(substitute(q), call)
  claim_check_query(q, call)
  lean_check_query_name(name, call)
  if (length(formals(q)) != 1L) {
    zt_proof_abort(
      "unsupported",
      "proof_assume() is for a query of one input table",
      kind = "assume",
      .call = call
    )
  }
  expr <- substitute(expr)
  cl <- claim_new(name, claim_text(expr), expr, parent.frame(), call)
  claims_store(name, "assumptions", cl)
  invisible(cl)
}

#' State that two queries give the same result
#'
#' `proof_same(q1, q2)` claims that the query `q2` gives a result wherever `q1`
#' does, and the same rows, in the same order: the same columns, of the
#' same types, with the same values, compared as [identical()] compares them
#' (`NA` equal to `NA` and `NaN` to `NaN`, `-0` equal to `0`, `NA` not equal
#' to `NaN`). `proof_same_total(q1, q2, col)` claims that `q2` gives a result
#' wherever `q1` does, and the same total of the column `col`: `zutable`'s
#' `sum(col)` of each result, compared the same way.
#'
#' Both are claims about `q1`, recorded under the name it is passed by, as
#' [proof_claim()] records one: `proof_check(q1, schema)` checks them, on input tables
#' of that schema, which `q2` takes too. The claim's description is made
#' from the call, as "same rows as q2" or "same total of col as q2", so a
#' repeated call replaces the earlier one. `q2` is recorded as it is when
#' `proof_same()` is called.
#'
#' Where `zutable` raises an error in `q1` (an `int32` out of range, a
#' join's `multiple = "error"`), the claim says nothing, as for [proof_claim()].
#' Where it raises one in `q2` and not in `q1`, the claim is false: a
#' rewrite that newly fails is not the same query. The claim goes one way:
#' that the two are equivalent is `proof_same(q1, q2)` and `proof_same(q2, q1)`. A
#' counterexample is run through `zutable`, which gives the two queries
#' different rows (or totals) on it, or raises an error in `q2` where `q1`
#' gives a result.
#'
#' Refused, with an error of class `zutable_proof_claim_error`: queries that do
#' not take the same arguments, and, by [proof_check()], for `proof_same()`, queries
#' whose results have different columns. [proof_check()] refuses an `r()` node in
#' either query, with an error of class `zutable_proof_unsupported_error`.
#'
#' @param q1,q2 The queries: functions of the same input tables, each
#'   passed by its name.
#' @param col The column whose total is compared: a name, unquoted, or one
#'   string. A column of both results, of a type `sum()` takes.
#' @return The recorded claim, invisibly.
#' @seealso [proof_check()], which checks it; [proof_claim()] for a claim about one
#'   query.
#' @export
#' @examples
#' library(zutable)
#' by_desk <- function(positions) {
#'   positions[pnl > 0L, .(total = sum(pnl)), by = desk]
#' }
#' by_desk_v2 <- function(positions) {
#'   positions[, .(desk, pnl)][pnl > 0L, .(total = sum(pnl)), by = desk]
#' }
#' proof_same(by_desk, by_desk_v2)
#' proof_same_total(by_desk, by_desk_v2, total)
proof_same <- function(q1, q2) {
  claim_pair(
    substitute(q1),
    substitute(q2),
    q1,
    q2,
    NULL,
    sys.call(),
    parent.frame()
  )
}

#' @rdname proof_same
#' @export
proof_same_total <- function(q1, q2, col) {
  call <- sys.call()
  col <- substitute(col)
  if (is.symbol(col)) {
    col <- as.character(col)
  }
  if (!is.character(col) || length(col) != 1L || is.na(col) || !nzchar(col)) {
    zt_proof_abort(
      "type",
      "`col` is a column of both results: a name, or one string",
      .call = call
    )
  }
  claim_pair(
    substitute(q1),
    substitute(q2),
    q1,
    q2,
    enc2utf8(col),
    call,
    parent.frame()
  )
}

# Records proof_same(q1, q2) (`col` NULL) or proof_same_total(q1, q2, col) as a claim
# about `q1`, of form "same" or "same_total", with the query `other` it
# compares `q1` with.
claim_pair <- function(e1, e2, q1, q2, col, call, env) {
  name <- query_name(e1, call)
  other <- query_name(e2, call)
  claim_check_query(q1, call)
  claim_check_query(q2, call)
  lean_check_query_name(name, call)
  text <- claim_text(call)
  args1 <- names(formals(q1))
  args2 <- names(formals(q2))
  if (!identical(args1, args2)) {
    zt_proof_abort(
      "claim",
      sprintf(
        "`%s` compares queries of the same inputs: %s takes (%s), %s takes (%s)",
        text,
        name,
        paste(args1, collapse = ", "),
        other,
        paste(args2, collapse = ", ")
      ),
      claim = text,
      .call = call
    )
  }
  description <- enc2utf8(
    if (is.null(col)) {
      sprintf("same rows as %s", other)
    } else {
      sprintf("same total of %s as %s", col, other)
    }
  )
  hand_name(description, call)
  cl <- structure(
    list(
      query = name,
      description = description,
      text = text,
      expr = call,
      form = if (is.null(col)) "same" else "same_total",
      args = list(),
      env = env,
      other = q2,
      other_name = other,
      col = col
    ),
    class = "zutable_proof_claim"
  )
  claims_store(name, "claims", cl)
  invisible(cl)
}

# Whether a claim compares two queries: proof_same() or proof_same_total().
claim_is_pair <- function(cl) cl$form %in% c("same", "same_total")

# The query whose result is `q`'s total of `col`, as proof_same_total() compares
# it: `function(<q's arguments>) q(...)[, .(zuproof_total = sum(col))]`.
claim_total <- function(q, col) {
  env <- new.env(parent = environment(q) %||% globalenv())
  assign(".zuproof_query", q, envir = env)
  inner <- as.call(c(
    list(as.name(".zuproof_query")),
    lapply(names(formals(q)), as.name)
  ))
  f <- function() NULL
  formals(f) <- formals(q)
  body(f) <- substitute(
    X[, .(zuproof_total = sum(COL))],
    list(X = inner, COL = as.name(col))
  )
  environment(f) <- env
  f
}

# Whether two zutable results are the same rows, as proof_same() means it: the
# same column names and each column identical(), so NA equals NA and NaN
# equals NaN, -0 equals 0, and NA is not NaN.
same_rows <- function(a, b) {
  a <- as.data.frame(a)
  b <- as.data.frame(b)
  if (!identical(names(a), names(b)) || nrow(a) != nrow(b)) {
    return(FALSE)
  }
  for (k in seq_along(a)) {
    if (!identical(a[[k]], b[[k]])) {
      return(FALSE)
    }
  }
  TRUE
}

# The name a query is recorded under: the symbol it is passed by, or the
# name after `pkg::`.
query_name <- function(expr, call = NULL) {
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
        "`q` is a query passed by its name, as in proof_claim(by_desk, ...):",
        "claims are recorded under that name"
      ),
      .call = call
    )
  }
  enc2utf8(as.character(expr))
}

claim_check_query <- function(q, call) {
  if (!is.function(q) || is.primitive(q)) {
    zt_proof_abort(
      "type",
      paste(
        "`q` is a query: a function of its input tables, as in",
        "function(x) x[v > 0L]"
      ),
      .call = call
    )
  }
}

claim_text <- function(expr) {
  enc2utf8(paste(deparse(expr, width.cutoff = 500L), collapse = " "))
}

# A claim or assumption: its form (`all`, `any` or `unique`) and arguments,
# checked against the forms of design D15. A name `..x` reads the variable
# `x` of `env`, the caller's, as zutable's `..x` does, once, now (zuproof#61): its
# value is recorded in `values`, named `..x`, and bound, as `x` and `..x`,
# in the environment zutable evaluates the claim in.
claim_new <- function(query, description, expr, env, call) {
  form <- claim_form(expr, call)
  dots <- unique(unlist(lapply(form$args, claim_dot_names)))
  values <- list()
  if (length(dots)) {
    scope <- new.env(parent = env)
    for (d in dots) {
      name <- substring(d, 3L)
      found <- tryCatch(
        list(value = eval(as.name(name), env)),
        error = function(cnd) NULL
      )
      if (is.null(found)) {
        zt_proof_abort(
          "claim",
          sprintf(
            "the claim `%s` reads `%s`, but `%s` is not a variable here",
            claim_text(expr),
            d,
            name
          ),
          claim = claim_text(expr),
          .call = call
        )
      }
      values[[d]] <- found$value
      assign(name, found$value, envir = scope)
      assign(d, found$value, envir = scope)
    }
    env <- scope
  }
  structure(
    list(
      query = query,
      description = description,
      text = claim_text(expr),
      expr = expr,
      form = form$form,
      args = form$args,
      env = env,
      values = values
    ),
    class = "zutable_proof_claim"
  )
}

# The names zutable reads as the caller's variables, `..x`, in an
# expression.
claim_dot_names <- function(e) {
  syms <- claim_symbols(e)
  syms[startsWith(syms, "..") & nchar(syms) > 2L]
}

# The bare names of an expression, as zutable resolves them (a column, else
# a variable of the caller): every symbol outside a call's function
# position, the type of cast(), and the right of `$` and `@`.
claim_symbols <- function(e) {
  if (is.symbol(e)) {
    name <- as.character(e)
    return(if (nzchar(name)) name else character())
  }
  if (!is.call(e)) {
    return(character())
  }
  head <- e[[1L]]
  args <- as.list(e)[-1L]
  if (is.symbol(head)) {
    fn <- as.character(head)
    if (fn %in% c("$", "@")) {
      args <- args[1L]
    } else if (identical(fn, "cast")) {
      args <- args[1L]
    }
  } else {
    args <- c(list(head), args)
  }
  unique(unlist(lapply(args, claim_symbols)))
}

# Refuses a bare name of the claim or assumption `cl` that is not one of
# `columns`, the result's (an input's): zutable would read it as a variable
# of the session at proof_check() time, and a misspelled column would become a
# constant (zuproof#61). `..x` names the variable, and `Inf` and `NaN`, which R
# spells as names, are the numbers.
claim_check_symbols <- function(cl, columns, what) {
  for (a in cl$args) {
    syms <- claim_symbols(a)
    bad <- setdiff(syms, c(columns, "Inf", "NaN"))
    bad <- bad[!(startsWith(bad, "..") & nchar(bad) > 2L)]
    if (length(bad)) {
      zt_proof_abort(
        "claim",
        sprintf(
          paste(
            "the claim `%s` reads `%s`, which is not a column of %s; a",
            "variable of the session is written `..%s`, and read when the",
            "claim is recorded"
          ),
          cl$text,
          bad[[1L]],
          what,
          bad[[1L]]
        ),
        claim = cl$text
      )
    }
  }
  invisible()
}

# The values a claim reads as `..x`, as the report prints them:
# "..x = 5L, ..y = \"a\"".
claim_values_text <- function(values) {
  paste(
    vapply(
      names(values),
      function(n) paste(n, "=", claim_value_text(values[[n]])),
      ""
    ),
    collapse = ", "
  )
}

# One value as R source that reads back the same: a double with the
# fewest significant digits that do, whatever `options()` say.
claim_value_text <- function(v) {
  if (is.double(v) && !is.object(v) && length(v) == 1L && is.finite(v)) {
    # sprintf() is C's, in the C numeric locale R keeps: "." whatever
    # OutDec says.
    for (d in 15:17) {
      text <- sprintf("%.*g", d, v)
      if (identical(as.numeric(text), v)) {
        return(text)
      }
    }
    # R's reader without a long double (arm64 macOS, --disable-long-double)
    # can miss by a unit near the subnormals: hexadecimal reads back exactly.
    return(deparse(v, control = "hexNumeric"))
  }
  if (inherits(v, "Date") && length(v) == 1L && !is.na(v)) {
    return(sprintf("as.Date(\"%s\")", format(v, "%Y-%m-%d")))
  }
  paste(
    deparse(
      v,
      control = c(
        "keepNA",
        "keepInteger",
        "niceNames",
        "showAttributes",
        "digits17"
      )
    ),
    collapse = " "
  )
}

claim_forms_text <- paste(
  "all(p), any(p), !anyDuplicated(k) and all_unique(k1, k2, ...)",
  "(design D15)"
)

claim_form <- function(expr, call = NULL) {
  refuse <- function(msg) {
    zt_proof_abort("claim", msg, claim = claim_text(expr), .call = call)
  }
  head <- if (is.call(expr) && is.symbol(expr[[1L]])) {
    as.character(expr[[1L]])
  } else {
    ""
  }
  args <- if (is.call(expr)) as.list(expr)[-1L] else list()
  unnamed <- is.null(names(args)) || all(!nzchar(names(args)))
  if (head %in% c("all", "any")) {
    if (length(args) != 1L || !unnamed) {
      refuse(sprintf(
        "%s() in a claim takes one condition and nothing else, as in %s(v > 0L)",
        head,
        head
      ))
    }
    form <- list(form = head, args = args)
  } else if (
    identical(head, "!") &&
      length(args) == 1L &&
      is.call(args[[1L]]) &&
      identical(args[[1L]][[1L]], as.name("anyDuplicated"))
  ) {
    keys <- as.list(args[[1L]])[-1L]
    if (length(keys) != 1L) {
      refuse(paste(
        "anyDuplicated() in a claim takes one key; for several keys,",
        "write all_unique(k1, k2) (design D15)"
      ))
    }
    if (!is.null(names(keys)) && nzchar(names(keys))) {
      refuse("anyDuplicated() in a claim takes one unnamed key")
    }
    form <- list(form = "unique", args = keys)
  } else if (identical(head, "all_unique")) {
    if (!length(args) || !unnamed) {
      refuse("all_unique() takes one or more unnamed keys")
    }
    form <- list(form = "unique", args = args)
  } else {
    refuse(paste0(
      "a claim is one of the forms ",
      claim_forms_text,
      "; this is not one"
    ))
  }
  for (a in form$args) {
    if ("r" %in% claim_calls(a)) {
      refuse(paste(
        "a claim's condition or key is zutable's vocabulary alone; it",
        "cannot call R with r() (design D15)"
      ))
    }
    agg <- claim_aggregates(a)
    if (length(agg)) {
      refuse(sprintf(
        paste(
          "a claim's condition or key is evaluated row by row; it cannot",
          "hold an aggregate, and this one calls %s() (design D15)"
        ),
        agg[[1L]]
      ))
    }
  }
  form
}

# The names of the functions an expression calls.
claim_calls <- function(e) {
  if (!is.call(e)) {
    return(character())
  }
  head <- if (is.symbol(e[[1L]])) as.character(e[[1L]]) else character()
  c(head, unlist(lapply(as.list(e)[-1L], claim_calls)))
}

# The aggregates of zutable's vocabulary an expression calls.
claim_aggregates <- function(e) {
  if (!is.call(e)) {
    return(character())
  }
  head <- if (is.symbol(e[[1L]])) as.character(e[[1L]]) else ""
  c(
    if (head %in% vocab_aggregates) head,
    unlist(lapply(as.list(e)[-1L], claim_aggregates))
  )
}

# Records a claim (`what` = "claims") or an assumption ("assumptions")
# about the query `name`, replacing one with the same description.
claims_store <- function(name, what, cl) {
  entry <- claims_registry[[name]] %||%
    list(claims = list(), assumptions = list())
  items <- entry[[what]]
  same <- vapply(
    items,
    function(x) identical(x$description, cl$description),
    NA
  )
  if (any(same)) {
    items[[which(same)[[1L]]]] <- cl
  } else {
    items[[length(items) + 1L]] <- cl
  }
  entry[[what]] <- items
  assign(name, entry, envir = claims_registry)
  invisible(cl)
}

claims_of <- function(name) {
  claims_registry[[name]] %||% list(claims = list(), assumptions = list())
}

# Forgets the claims and assumptions about `name` (every query's when
# NULL): for the tests.
claims_clear <- function(name = NULL) {
  names <- if (is.null(name)) ls(claims_registry, all.names = TRUE) else name
  rm(
    list = intersect(names, ls(claims_registry, all.names = TRUE)),
    envir = claims_registry
  )
  invisible()
}

# The columns a claim's arguments become in the select that types and
# evaluates them.
claim_columns <- function(cl) paste0("zuproof_arg", seq_along(cl$args))

# `.(zuproof_arg1 = <arg1>, ...)`.
claim_select <- function(cl) {
  as.call(c(list(as.name(".")), stats::setNames(cl$args, claim_columns(cl))))
}

# `x[, .(zuproof_arg1 = ...)]` for a table `x` (a symbol).
claim_bracket <- function(cl, x) {
  substitute(X[, J], list(X = x, J = claim_select(cl)))
}

# The claim's arguments typed by zutable: the select node of the plan of
# `q`, or of its input `input` when `target` is "input", followed by the
# claim's select. A list of `node` (that select node) and `exprs`, its
# typed expressions, in the claim's order.
claim_typed <- function(cl, q, schema, plan, target) {
  env <- new.env(parent = cl$env)
  args <- names(formals(q))
  if (identical(target, "result")) {
    assign(".zuproof_query", q, envir = env)
    inner <- as.call(c(list(as.name(".zuproof_query")), lapply(args, as.name)))
    sch <- schema
  } else {
    if (length(args) != 1L) {
      zt_proof_abort(
        "unsupported",
        "proof_assume() is for a query of one input table",
        kind = "assume"
      )
    }
    inner <- as.name(args[[1L]])
    sch <- schema
  }
  # A bare name is a column of the target (zuproof#61).
  target_node <- if (identical(target, "result")) {
    plan$nodes[[length(plan$nodes)]]
  } else {
    plan$nodes[[1L]]
  }
  claim_check_symbols(
    cl,
    vapply(target_node$schema, function(c) c$name, ""),
    if (identical(target, "result")) "the result" else "the input"
  )
  f <- function() NULL
  formals(f) <- formals(q)
  body(f) <- claim_bracket(cl, inner)
  environment(f) <- env
  p <- zutable::zt_plan(f, sch)
  nodes <- p$nodes
  n <- length(nodes)
  prefix <- if (identical(target, "result")) plan$nodes else plan$nodes[1L]
  if (
    n != length(prefix) + 1L || !identical(nodes[seq_along(prefix)], prefix)
  ) {
    zt_proof_abort(
      "plan",
      sprintf(
        "zutable planned the claim `%s` as more than one step after the query",
        cl$text
      )
    )
  }
  node <- nodes[[n]]
  if (identical(node$kind, "aggregate")) {
    zt_proof_abort(
      "claim",
      sprintf(
        "the claim `%s` aggregates; its arguments are evaluated row by row (design D15)",
        cl$text
      ),
      claim = cl$text
    )
  }
  if (
    !identical(node$kind, "project") ||
      !identical(names(node$exprs), claim_columns(cl))
  ) {
    zt_proof_abort(
      "plan",
      sprintf(
        "zutable planned the claim `%s` as a `%s` step",
        cl$text,
        node$kind
      )
    )
  }
  list(node = node, exprs = unname(node$exprs))
}

# The Lean text of a claim's form on the table `res` (a Lean term) of row
# structure `row`, on a reading of float64 (lean_translate()):
# list(prop, entries), where prop is the Prop. A float64 key compares as
# zutable groups it: on Float by `Zt.key64` (NaN with NaN, -0 with 0), on
# the exact reading as a Rat. On the exact reading, a call only Float has
# is refused with a `zutable_proof_unsupported_error` of kind "exact".
claim_lean_form <- function(cl, typed, row, res, reading = "float") {
  st <- new.env(parent = emptyenv())
  st$entries <- list()
  st$reading <- reading
  st$checks <- list(row = character(), group = character())
  ctx <- lean_row_ctx(row, typed$node$id)
  types <- vapply(typed$exprs, lean_type_of, "")
  if (cl$form %in% c("all", "any") && !identical(types[[1L]], "bool")) {
    zt_proof_abort(
      "claim",
      sprintf(
        "%s() in the claim `%s` takes a condition, and zutable types it as %s",
        cl$form,
        cl$text,
        types[[1L]]
      ),
      claim = cl$text
    )
  }
  texts <- vapply(typed$exprs, lean_expr, "", ctx = ctx, st = st)
  if (identical(cl$form, "unique") && identical(reading, "float")) {
    keys <- types == "float64"
    texts[keys] <- sprintf("(ZuProof.Zt.key64 %s)", texts[keys])
  }
  forall <- "\u2200"
  exists <- "\u2203"
  mem <- "\u2208"
  body <- switch(
    cl$form,
    all = sprintf("%s r %s %s, %s = some true", forall, mem, res, texts[[1L]]),
    any = sprintf("%s r %s %s, %s = some true", exists, mem, res, texts[[1L]]),
    unique = sprintf(
      "(%s.map fun (r : %s) => %s).Nodup",
      res,
      row$struct,
      if (length(texts) == 1L) {
        texts[[1L]]
      } else {
        sprintf("(%s)", paste(texts, collapse = ", "))
      }
    )
  )
  checks <- unique(st$checks$row)
  if (length(checks)) {
    body <- sprintf(
      "(%s r %s %s, ZuProof.firstFail [%s] = none) %s (%s)",
      forall,
      mem,
      res,
      paste(checks, collapse = ", "),
      "\u2227",
      body
    )
  }
  list(prop = body, entries = st$entries)
}

# A claim's form on the exact reading: list(prop), or list(refusal), the
# condition saying why it has none.
claim_exact_form <- function(cl, typed, row, res) {
  tryCatch(
    list(prop = claim_lean_form(cl, typed, row, res, "exact")$prop),
    zutable_proof_unsupported_error = function(cnd) {
      if (!identical(cnd$kind, "exact")) {
        stop(cnd)
      }
      list(refusal = cnd)
    }
  )
}

# Whether a typed claim computes a float64: its arguments, or a call in
# them.
claim_uses_float64 <- function(typed) {
  has <- function(x) {
    if (!is.list(x)) {
      return(FALSE)
    }
    type <- x[["type"]]
    (is.list(type) && identical(type[["id"]], "float64")) ||
      any(vapply(x, has, NA))
  }
  any(vapply(typed$exprs, has, NA))
}

# The Lean pieces of a query's claims (design §5.4): a list of
#
# - params: the binders of the inputs, `(t1 : ZuProof.Table Row1)`;
# - args: the input variables, `t1`;
# - hyps: the hypotheses, each a Prop on the inputs: a NOT NULL column has
#   no NA, and each assumption;
# - claims: per claim, `form`, a Prop on `res` (and `res2`, for a claim
#   comparing two queries), and `statement`, the theorem: for every input
#   meeting the hypotheses, the form holds on the query's exact result; for
#   a claim comparing two queries where the second can fail, `ok`, that it
#   gives a result wherever the first does, `ok_statement` and
#   `rows_statement`, the theorem's two parts (pair_lean(), D25);
#   `structs`, the row structures of the results the form takes;
#   `results`, those results on the inputs (`(query t1)`); `runs`, the
#   same as zutable runs them (`run t1`); `queries`, the definitions the
#   script unfolds; `exact`, the same on the exact reading (design D13,
#   D16), with its own params and hyps, its `structs`, `queries` and
#   `applied`, the results on the inputs read exactly, or NULL; and
#   `exact_refusal`, why a claim on a query with a float64 has no exact
#   reading, or NULL;
# - exact: the exact reading's params and hyps, or NULL;
# - float64: whether a claim or assumption computes a float64, which
#   proof_check() gives an exact reading when the query has none.
#
# `sides` gives, per claim, the two queries of a proof_same() or proof_same_total()
# claim (check_sides()), and NULL for the others.
claims_lean <- function(
  q,
  schema,
  plan,
  tr,
  claims,
  assumptions,
  sides = list()
) {
  ids <- vapply(tr$inputs, `[[`, 0L, "id")
  params <- sprintf(
    "(t%d : ZuProof.Table %s)",
    ids,
    vapply(tr$inputs, `[[`, "", "struct")
  )
  args <- paste0("t", ids)
  forall <- "\u2200"
  mem <- "\u2208"
  hyps <- character()
  for (k in seq_along(tr$inputs)) {
    row <- tr$inputs[[k]]
    cols <- plan$nodes[[row$id]]$schema
    for (col in cols) {
      if (identical(col$nullable, FALSE)) {
        hyps <- c(
          hyps,
          sprintf(
            "%s r %s %s, r.%s.isSome = true",
            forall,
            mem,
            args[[k]],
            row$fields[[col$name]]
          )
        )
      }
    }
  }
  exact <- tr$exact
  refusal <- tr$exact_refusal
  ex_hyps <- hyps
  float64 <- FALSE
  for (a in assumptions) {
    typed <- claim_typed(a, q, schema, plan, "input")
    float64 <- float64 || claim_uses_float64(typed)
    hyps <- c(hyps, claim_lean_form(a, typed, tr$inputs[[1L]], args[[1L]])$prop)
    if (!is.null(exact) && is.null(refusal)) {
      ex <- claim_exact_form(a, typed, exact$inputs[[1L]], args[[1L]])
      refusal <- ex$refusal
      ex_hyps <- c(ex_hyps, ex$prop)
    }
  }
  if (!is.null(refusal)) {
    exact <- NULL
  }
  ex_params <- if (!is.null(exact)) {
    sprintf(
      "(t%d : ZuProof.Table %s)",
      ids,
      vapply(exact$inputs, `[[`, "", "struct")
    )
  }
  statement <- function(params, hyps, concl) {
    paste0(
      forall,
      " ",
      paste(params, collapse = " "),
      ",\n      ",
      paste0(c(sprintf("(%s)", hyps), concl), collapse = " \u2192\n      ")
    )
  }
  result <- sprintf("(query %s)", paste(args, collapse = " "))
  vars <- stats::setNames(args, vapply(tr$inputs, `[[`, "", "name"))
  mapped <- if (!is.null(exact)) {
    stats::setNames(sprintf("(%s.map %s)", args, tr$exact$maps), names(vars))
  }
  out <- lapply(seq_along(claims), function(i) {
    cl <- claims[[i]]
    if (claim_is_pair(cl)) {
      sd <- if (i <= length(sides)) sides[[i]]
      if (is.null(sd)) {
        stop("claims_lean() needs the two queries of ", cl$text, call. = FALSE)
      }
      float64 <<- float64 ||
        any(vapply(sd, function(x) lean_uses_float64(x$plan$nodes), NA))
      p <- pair_lean(cl, sd, vars, mapped, exact, refusal)
      if (!is.null(p$exact)) {
        p$exact$statement <- statement(ex_params, ex_hyps, p$exact$concl)
      }
      p$statement <- statement(params, hyps, p$concl)
      if (!is.null(p$ok)) {
        # The theorem is the two parts, each proven on its own (D25).
        p$rows_statement <- p$statement
        p$ok_statement <- statement(params, hyps, p$ok)
        p$statement <- statement(
          params,
          hyps,
          sprintf("(%s) \u2227\n      (%s)", p$ok, p$concl)
        )
      }
      return(p)
    }
    typed <- claim_typed(cl, q, schema, plan, "result")
    float64 <<- float64 || claim_uses_float64(typed)
    form <- claim_lean_form(cl, typed, tr$result, "res")$prop
    concl <- claim_lean_form(cl, typed, tr$result, result)$prop
    ex <- NULL
    ex_refusal <- refusal
    if (!is.null(exact)) {
      ex_form <- claim_exact_form(cl, typed, exact$result, "res")
      ex_refusal <- ex_form$refusal
      if (is.null(ex_refusal)) {
        ex_concl <- claim_exact_form(
          cl,
          typed,
          exact$result,
          sprintf("(Exact.query %s)", paste(args, collapse = " "))
        )$prop
        ex <- list(
          form = ex_form$prop,
          statement = statement(ex_params, ex_hyps, ex_concl),
          structs = exact$result$struct,
          queries = "Exact.query",
          applied = sprintf(
            "(Exact.query %s)",
            paste(mapped, collapse = " ")
          )
        )
      }
    }
    list(
      claim = cl,
      form = form,
      statement = statement(params, hyps, concl),
      structs = tr$result$struct,
      results = result,
      runs = sprintf("run %s", paste(args, collapse = " ")),
      queries = "query",
      exact = ex,
      exact_refusal = ex_refusal
    )
  })
  list(
    params = params,
    args = args,
    hyps = hyps,
    claims = out,
    exact = if (!is.null(exact)) list(params = ex_params, hyps = ex_hyps),
    float64 = float64
  )
}

# The Lean pieces of a proof_same() or proof_same_total() claim `cl` (design §5.4) on
# its two queries `sd` (check_sides()), as claims_lean() lists them, with
# `concl` the conclusion of its statement about the rows. The form says the
# two results are the same rows: each row as a list of `ZuProof.Key`, a
# float64 by `Zt.key64` (identical()'s equality: NaN with NaN, -0 with 0)
# on Float, as the rational on the exact reading. `ok` says that the second
# query gives a result wherever the first does, `(run t1).isOk = true ->
# (Other1.run t1).isOk = true`, or is NULL when the second cannot fail
# (D25); `run_queries` names the two runs for the script. `vars` and
# `mapped` are the inputs, and the inputs read exactly, named by input;
# `exact` and `refusal`, the first query's exact reading or why it has
# none.
pair_lean <- function(cl, sd, vars, mapped, exact, refusal) {
  res <- c("res", "res2")
  rows <- lapply(sd, function(x) x$tr$result)
  pair_columns(cl, sd, rows)
  call <- function(x, query, args) {
    sprintf(
      "(%s%s %s)",
      x$prefix,
      query,
      paste(args[vapply(x$tr$inputs, `[[`, "", "name")], collapse = " ")
    )
  }
  structs <- unname(mapply(pair_struct, sd, rows))
  results <- vapply(sd, call, "", query = "query", args = vars)
  ex <- NULL
  ex_refusal <- refusal
  if (is.null(ex_refusal)) {
    ex_refusal <- Find(
      Negate(is.null),
      lapply(sd, function(x) x$tr$exact_refusal)
    )
  }
  if (!is.null(exact) && is.null(ex_refusal)) {
    ex_rows <- lapply(sd, function(x) x$tr$exact$result)
    ex_structs <- unname(mapply(pair_struct, sd, ex_rows))
    ex <- list(
      form = pair_form(ex_rows, ex_structs, res, "exact"),
      concl = pair_form(
        ex_rows,
        ex_structs,
        vapply(sd, call, "", query = "Exact.query", args = vars),
        "exact"
      ),
      structs = ex_structs,
      queries = paste0(vapply(sd, `[[`, "", "prefix"), "Exact.query"),
      applied = vapply(sd, call, "", query = "Exact.query", args = mapped)
    )
  }
  runs <- vapply(
    sd,
    function(x) {
      sprintf(
        "%srun %s",
        x$prefix,
        paste(vars[vapply(x$tr$inputs, `[[`, "", "name")], collapse = " ")
      )
    },
    ""
  )
  # The second query gives a result wherever the first does (zuproof#26): said
  # only when its run has a check that can fail, else it always does.
  ok <- if (isTRUE(sd[[2L]]$tr$checks)) {
    sprintf("(%s).isOk = true \u2192 (%s).isOk = true", runs[[1L]], runs[[2L]])
  }
  list(
    claim = cl,
    form = pair_form(rows, structs, res, "float"),
    concl = pair_form(rows, structs, results, "float"),
    ok = ok,
    structs = structs,
    results = results,
    runs = runs,
    queries = paste0(vapply(sd, `[[`, "", "prefix"), "query"),
    run_queries = paste0(vapply(sd, `[[`, "", "prefix"), "run"),
    exact = ex,
    exact_refusal = ex_refusal
  )
}

# A side's result structure, named from the first query's namespace: a row
# of an input it shares is already qualified.
pair_struct <- function(x, row) {
  if (isTRUE(row$shared)) row$struct else paste0(x$prefix, row$struct)
}

# proof_same() compares results of the same columns, of the same types.
pair_columns <- function(cl, sd, rows) {
  cols <- lapply(rows, function(r) paste(names(r$types), r$types))
  if (!identical(cols[[1L]], cols[[2L]])) {
    zt_proof_abort(
      "claim",
      sprintf(
        paste(
          "`%s` compares results of the same columns, but %s gives (%s)",
          "and %s gives (%s)"
        ),
        cl$text,
        cl$query,
        paste(cols[[1L]], collapse = ", "),
        cl$other_name,
        paste(cols[[2L]], collapse = ", ")
      ),
      claim = cl$text
    )
  }
}

# `(res.map fun (r : S1) => [keys]) = (res2.map fun (r : S2) => [keys])`.
pair_form <- function(rows, structs, res, reading) {
  sides <- vapply(
    seq_along(rows),
    function(k) {
      row <- rows[[k]]
      keys <- sprintf("ZuProof.Key.%s r.%s", row$types, row$fields)
      fl <- row$types == "float64"
      keys[fl] <- if (identical(reading, "exact")) {
        sprintf("ZuProof.Key.exact r.%s", row$fields[fl])
      } else {
        sprintf("ZuProof.Key.float64 (ZuProof.Zt.key64 r.%s)", row$fields[fl])
      }
      sprintf(
        "(%s.map fun (r : %s) => (%s : List ZuProof.Key))",
        res[[k]],
        structs[[k]],
        paste0("[", paste(keys, collapse = ", "), "]")
      )
    },
    ""
  )
  paste(sides, collapse = " = ")
}

# A claim evaluated by zutable on a table `x` (a zutable): isTRUE() of its
# form, with base R's all(), any() and anyDuplicated() (design D15). A
# value error evaluating it makes it FALSE, not TRUE.
claim_eval <- function(cl, x) {
  env <- new.env(parent = cl$env)
  assign(".zuproof_table", x, envir = env)
  vals <- tryCatch(
    eval(claim_bracket(cl, as.name(".zuproof_table")), env),
    zutable_value_error = function(e) NULL
  )
  if (is.null(vals)) {
    return(FALSE)
  }
  vals <- as.data.frame(vals)[claim_columns(cl)]
  switch(
    cl$form,
    all = isTRUE(all(vals[[1L]])),
    any = isTRUE(any(vals[[1L]])),
    unique = isTRUE(
      !anyDuplicated(if (ncol(vals) == 1L) vals[[1L]] else vals)
    )
  )
}

#' @export
print.zutable_proof_claim <- function(x, ...) {
  cat(sprintf(
    "<zutable proof claim about `%s`> %s: %s\n",
    x$query,
    x$description,
    x$text
  ))
  if (length(x$values)) {
    cat("  with ", claim_values_text(x$values), "\n", sep = "")
  }
  invisible(x)
}
