# Claims and assumptions (design §5.4, D15): what the user states about a
# query, recorded by query name until check() reads them.

claims_registry <- new.env(parent = emptyenv())

#' State a property of a query
#'
#' `claim()` records a property of the result of the query `q`, which
#' [check()] states as a Lean theorem and tries to prove. `assume()` records
#' a property of the query's input, which every claim about `q` takes as a
#' hypothesis.
#'
#' Both are recorded under the name `q` is passed by, for the session:
#' `check(q, ...)` reads the claims recorded under the same name. A claim
#' with the description of an earlier one about the same query replaces it,
#' and so does an assumption with the same expression, so a script can be
#' run again.
#'
#' @section Claim forms:
#' A claim is one of these forms, whose arguments are `zutable` expressions
#' over the columns of the result (for `assume()`, of the input), typed and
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
#' input table of the schema [check()] is given.
#'
#' Refused, with an error of class `zuproof_claim_error`: any other form,
#' an aggregate (`sum()`, `count()`, ...) inside an argument, and
#' `anyDuplicated()` with a second argument, for which `all_unique()` is
#' the form.
#'
#' @param q The query: a function of its input tables, passed by its name,
#'   as [check()] will be given it.
#' @param description What the claim says, in words: one string, which
#'   names the claim in the report.
#' @param expr The claim (for `assume()`, the assumption): one of the forms
#'   above, not evaluated.
#' @return The recorded claim or assumption, invisibly.
#' @seealso [check()], which checks the claims.
#' @export
#' @examples
#' library(zutable)
#' by_desk <- function(positions) {
#'   positions[pnl > 0L, .(total = sum(pnl), n = count()), by = desk]
#' }
#' claim(by_desk, "one row per desk", !anyDuplicated(desk))
#' claim(by_desk, "every desk has a position", all(n >= 1L))
#' assume(by_desk, all(!is.na(desk)))
claim <- function(q, description, expr) {
  call <- sys.call()
  name <- query_name(substitute(q), call)
  claim_check_query(q, call)
  if (
    !is.character(description) ||
      length(description) != 1L ||
      is.na(description) ||
      !nzchar(description)
  ) {
    zuproof_abort(
      "type",
      "`description` is one string that is not empty or NA",
      .call = call
    )
  }
  expr <- substitute(expr)
  cl <- claim_new(name, enc2utf8(description), expr, parent.frame(), call)
  claims_store(name, "claims", cl)
  invisible(cl)
}

#' @rdname claim
#' @export
assume <- function(q, expr) {
  call <- sys.call()
  name <- query_name(substitute(q), call)
  claim_check_query(q, call)
  expr <- substitute(expr)
  cl <- claim_new(name, claim_text(expr), expr, parent.frame(), call)
  claims_store(name, "assumptions", cl)
  invisible(cl)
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
    zuproof_abort(
      "type",
      paste(
        "`q` is a query passed by its name, as in claim(by_desk, ...):",
        "claims are recorded under that name"
      ),
      .call = call
    )
  }
  enc2utf8(as.character(expr))
}

claim_check_query <- function(q, call) {
  if (!is.function(q) || is.primitive(q)) {
    zuproof_abort(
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
# checked against the forms of design D15.
claim_new <- function(query, description, expr, env, call) {
  form <- claim_form(expr, call)
  structure(
    list(
      query = query,
      description = description,
      text = claim_text(expr),
      expr = expr,
      form = form$form,
      args = form$args,
      env = env
    ),
    class = "zuproof_claim"
  )
}

claim_forms_text <- paste(
  "all(p), any(p), !anyDuplicated(k) and all_unique(k1, k2, ...)",
  "(design D15)"
)

claim_form <- function(expr, call = NULL) {
  refuse <- function(msg) {
    zuproof_abort("claim", msg, claim = claim_text(expr), .call = call)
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
      zuproof_abort(
        "unsupported",
        "assume() is for a query of one input table",
        kind = "assume"
      )
    }
    inner <- as.name(args[[1L]])
    sch <- schema
  }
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
    zuproof_abort(
      "plan",
      sprintf(
        "zutable planned the claim `%s` as more than one step after the query",
        cl$text
      )
    )
  }
  node <- nodes[[n]]
  if (identical(node$kind, "aggregate")) {
    zuproof_abort(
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
    zuproof_abort(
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
# is refused with a `zuproof_unsupported_error` of kind "exact".
claim_lean_form <- function(cl, typed, row, res, reading = "float") {
  st <- new.env(parent = emptyenv())
  st$entries <- list()
  st$reading <- reading
  st$checks <- list(row = character(), group = character())
  ctx <- lean_row_ctx(row, typed$node$id)
  types <- vapply(typed$exprs, lean_type_of, "")
  if (cl$form %in% c("all", "any") && !identical(types[[1L]], "bool")) {
    zuproof_abort(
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
    zuproof_unsupported_error = function(cnd) {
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
# - claims: per claim, `form`, a Prop on `res`, and `statement`, the
#   theorem: for every input meeting the hypotheses, the form holds on the
#   query's exact result; `exact`, the same on the exact reading (design
#   D13, D16), with its own params and hyps, or NULL; and `exact_refusal`,
#   why a claim on a query with a float64 has no exact reading, or NULL;
# - exact: the exact reading's params and hyps, or NULL;
# - float64: whether a claim or assumption computes a float64, which
#   check() gives an exact reading when the query has none.
claims_lean <- function(q, schema, plan, tr, claims, assumptions) {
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
  out <- lapply(claims, function(cl) {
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
          statement = statement(ex_params, ex_hyps, ex_concl)
        )
      }
    }
    list(
      claim = cl,
      form = form,
      statement = statement(params, hyps, concl),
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
print.zuproof_claim <- function(x, ...) {
  cat(sprintf(
    "<zuproof claim about `%s`> %s: %s\n",
    x$query,
    x$description,
    x$text
  ))
  invisible(x)
}
