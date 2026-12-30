# r() nodes (design §5.6, D7, D18): how the translator reads a node that
# calls R code, at one of three levels.
#
# A node `r(g(a1, ...), type)` is read, in this order:
#
# - level 2, translated: `g` is a symbol that resolves, in the query's
#   environment, to the very function lean_as() recorded under that name.
#   Each argument must then be a column of the type the signature gives,
#   and the node is the Lean definition, row by row, through an opaque
#   `R.<g>` and the axiom `R.<g>_eq` that it is the definition;
# - level 3, derived: `g` resolves to a closure whose body zutable plans as
#   one expression of the node's type on the argument columns, with no
#   r() of its own: the body is translated in the node's place, as if the
#   query held it;
# - level 1, opaque: otherwise, an axiom `r<k>` of the node's type, a
#   function of the whole columns the node names (D18), one per call of
#   the R code in the plan, and inside an aggregate's argument of the
#   group's key too (D30). A row reads its value by position
#   (`ZuProof.rCell`), so it needs a step that gives rows their position:
#   `where`, `select`, and an aggregate's argument, read on the group's
#   rows. Anywhere else (a `by` key, a group-level expression outside an
#   aggregate, a claim) it is refused, kind "r".

# The deparsed R code of a node, on one line.
r_code <- function(expr) {
  paste(deparse(expr, width.cutoff = 500L), collapse = " ")
}

# How the node `e` (a plan expression of kind "r") reads, for a row whose
# columns have the types `col_types` (named), with names resolved in `env`
# (NULL: every node is level 1). A list of `level`, `text` (the node as R
# code), `expr`, `type` (its result type), `columns` (those it names, as
# the plan lists them), `key` (equal for equal R code on equal types; for
# level 1, the node's position in the plan, `zuproof_at` of r_number(), so
# each call is its own axiom, D30), and per level:
#
# - 1: `arg_types`, the types of `columns`;
# - 2: `fn`, `f`, `definition`, `args`, `result` (lean_as()'s record) and
#   `cols`, the argument columns in the function's order;
# - 3: `fn`, `f`, `args` (the argument columns' types), `result`, `cols`,
#   `formals`, `body`, zutable's typed plan expression of the body, whose
#   columns are the formals (input 1), and `plan`, the plan of the body as
#   a select on a table of the formals (the differential test's).
r_resolve <- function(e, env, col_types, node) {
  type <- e$type$id
  if (!is.character(e$columns) && !is.null(e$columns)) {
    zt_proof_abort("plan", sprintf("node %d has a malformed r()", node))
  }
  columns <- as.character(e$columns)
  if (!all(columns %in% names(col_types))) {
    zt_proof_abort(
      "plan",
      sprintf("node %d's r() reads a column its input does not have", node)
    )
  }
  text <- sprintf("r(%s, %s)", r_code(e$expr), type)
  base <- list(
    text = enc2utf8(text),
    expr = e$expr,
    type = type,
    columns = columns,
    key = paste(c(text, columns, unname(col_types[columns])), collapse = "\r")
  )
  opaque <- c(base, list(level = 1L, arg_types = unname(col_types[columns])))
  if (!is.null(e[["zuproof_at"]])) {
    # Each call is evaluated on its own by zutable: one axiom per position,
    # not per R code (D30).
    opaque$key <- paste0("at\r", e[["zuproof_at"]])
  }
  call <- e$expr
  if (is.null(env) || !is.call(call) || !is.symbol(call[[1L]])) {
    return(opaque)
  }
  fn <- as.character(call[[1L]])
  f <- get0(fn, envir = env, mode = "function", inherits = TRUE)
  if (is.null(f)) {
    return(opaque)
  }
  rec <- lean_as_of(fn)
  if (!is.null(rec) && identical(rec$f, f)) {
    return(r_translated(base, rec, call, col_types, node))
  }
  if (is.primitive(f)) {
    return(opaque)
  }
  cols <- r_call_columns(call, f, col_types)
  if (is.null(cols) || !length(cols)) {
    return(opaque)
  }
  typed <- r_body_typed(f, names(cols), unname(col_types[cols]), type)
  if (is.null(typed)) {
    return(opaque)
  }
  c(
    base,
    list(
      level = 3L,
      fn = fn,
      f = f,
      args = unname(col_types[cols]),
      result = type,
      cols = unname(cols),
      formals = names(cols),
      body = typed$expr,
      plan = typed$plan
    )
  )
}

# The columns a call of the closure `f` passes to its formals, in their
# order and named by them, or NULL: when an argument is not a bare column
# of `col_types`, a formal is left to its default, or `f` takes `...`.
r_call_columns <- function(call, f, col_types) {
  if (is.primitive(f) || "..." %in% names(formals(f))) {
    return(NULL)
  }
  mc <- tryCatch(match.call(f, call), error = function(e) NULL)
  if (is.null(mc)) {
    return(NULL)
  }
  args <- as.list(mc)[-1L]
  formal <- names(formals(f))
  if (!setequal(names(args), formal) || length(args) != length(formal)) {
    return(NULL)
  }
  args <- args[formal]
  ok <- vapply(
    args,
    function(a) is.symbol(a) && as.character(a) %in% names(col_types),
    NA
  )
  if (!all(ok)) {
    return(NULL)
  }
  vapply(args, as.character, "")
}

# A level-2 node: lean_as()'s record `rec` for the call `call`, whose
# arguments must be the signature's columns.
r_translated <- function(base, rec, call, col_types, node) {
  refuse <- function(why) {
    zt_proof_abort(
      "type",
      sprintf(
        paste(
          "node %d calls `%s` as %s, but lean_as() translates it as %s(%s)",
          "called on columns of those types, as in r(%s(%s), %s): %s"
        ),
        node,
        rec$fn,
        base$text,
        rec$result,
        paste(rec$args, collapse = ", "),
        rec$fn,
        paste0("x", seq_along(rec$args), collapse = ", "),
        rec$result,
        why
      ),
      fn = rec$fn,
      node = node
    )
  }
  if (!identical(base$type, rec$result)) {
    refuse(sprintf("the node is declared %s", base$type))
  }
  f <- rec$f
  cols <- if (is.primitive(f)) {
    args <- as.list(call)[-1L]
    ok <- is.null(names(args)) &&
      all(vapply(
        args,
        function(a) is.symbol(a) && as.character(a) %in% names(col_types),
        NA
      ))
    if (ok) vapply(args, as.character, "")
  } else {
    r_call_columns(call, f, col_types)
  }
  if (is.null(cols)) {
    refuse("its arguments are not bare columns")
  }
  if (length(cols) != length(rec$args)) {
    refuse(sprintf("it is given %d arguments", length(cols)))
  }
  got <- unname(col_types[cols])
  if (!identical(got, rec$args)) {
    refuse(sprintf("its arguments are %s", paste(got, collapse = ", ")))
  }
  c(
    base,
    list(
      level = 2L,
      fn = rec$fn,
      f = f,
      definition = rec$definition,
      args = rec$args,
      result = rec$result,
      cols = unname(cols)
    )
  )
}

# The body of the closure `f`, typed by zutable as a select would type it
# on a table whose columns are `formals`, of `types`: list(expr, plan), its
# plan expression and the plan of that select, or NULL when zutable does not plan it as one expression of type `type`
# (a call outside the vocabulary, an aggregate, an r() of its own).
r_body_typed <- function(f, formals, types, type) {
  body <- body(f)
  if (is.call(body) && identical(body[[1L]], as.name("{"))) {
    if (length(body) != 2L) {
      return(NULL)
    }
    body <- body[[2L]]
  }
  schema <- tryCatch(
    eval(as.call(c(
      list(quote(zutable::schema)),
      stats::setNames(lapply(types, as.name), formals)
    ))),
    error = function(e) NULL
  )
  if (is.null(schema)) {
    return(NULL)
  }
  g <- function(.zuproof_table) NULL
  body(g) <- substitute(
    .zuproof_table[, .(zuproof_r = B)],
    list(B = body)
  )
  environment(g) <- environment(f)
  plan <- tryCatch(zutable::zt_plan(g, schema), error = function(e) NULL)
  if (is.null(plan) || length(plan$nodes) != 2L) {
    return(NULL)
  }
  node <- plan$nodes[[2L]]
  expr <- node$exprs$zuproof_r
  if (
    !identical(node$kind, "project") ||
      is.null(expr) ||
      !identical(expr$type$id, type) ||
      r_has_kind(expr, c("r", "window"))
  ) {
    return(NULL)
  }
  list(expr = expr, plan = plan)
}

# Whether a plan expression holds a node of one of `kinds`.
r_has_kind <- function(e, kinds) {
  if (!is.list(e)) {
    return(FALSE)
  }
  if (is.character(e$kind) && e$kind %in% kinds) {
    return(TRUE)
  }
  any(vapply(e$args %||% list(), r_has_kind, NA, kinds = kinds))
}

# A level-3 body with its formals' columns read as the columns `cols`
# (named by formal) of the input `input`.
r_body_columns <- function(e, cols, input) {
  if (!is.list(e)) {
    return(e)
  }
  if (identical(e$kind, "column")) {
    e$name <- unname(cols[[e$name]])
    e$input <- input
    return(e)
  }
  if (!is.null(e$args)) {
    e$args <- lapply(e$args, r_body_columns, cols = cols, input = input)
  }
  e
}

# The plan's `nodes`, each r() node given its position, `zuproof_at`: the
# number of its node in the plan, and its rank among that node's r() calls
# in the order the plan lists them (D30). Both readings translate the same
# positions, so a node is the same axiom in each.
r_number <- function(nodes) {
  lapply(seq_along(nodes), function(i) {
    k <- 0L
    walk <- function(x) {
      if (identical(x[["kind"]], "r")) {
        k <<- k + 1L
        x[["zuproof_at"]] <- sprintf("%d.%d", i, k)
        return(x)
      }
      for (j in seq_along(x)) {
        if (is.list(x[[j]])) {
          x[[j]] <- walk(x[[j]])
        }
      }
      x
    }
    if (is.list(nodes[[i]])) walk(nodes[[i]]) else nodes[[i]]
  })
}

# The translation-wide record of a query's r() nodes, shared by its two
# readings so that a node has one name in both: `recs`, by key, in order.
r_nodes_new <- function(env) {
  rs <- new.env(parent = emptyenv())
  rs$env <- env
  rs$recs <- list()
  rs
}

# The record of node `e` read in `ctx`, resolved once per translation; a
# level-1 node is named `r<k>`, k its rank among the level-1 nodes, a
# level-2 one `R.<function>`.
r_node_record <- function(e, ctx, st) {
  rs <- st$rs
  rec <- r_resolve(e, rs$env, ctx$row$types, ctx$node)
  old <- rs$recs[[rec$key]]
  if (!is.null(old)) {
    return(old)
  }
  rec$name <- switch(
    rec$level,
    sprintf(
      "r%d",
      1L + sum(vapply(rs$recs, function(x) x$level == 1L, NA))
    ),
    paste0("R.", lean_ident(rec$fn, "the R function")),
    NA_character_
  )
  rs$recs[[rec$key]] <- rec
  rec
}

# A row scope's let-bound columns: where a level-1 node's value lives.
lean_scope <- function() {
  sc <- new.env(parent = emptyenv())
  sc$lets <- list()
  sc
}

# The term of an r() node in the context `ctx` (design §5.6).
lean_r <- function(e, ctx, st) {
  if (identical(ctx$mode, "group") || is.null(ctx$row$types)) {
    lean_r_refuse(
      e,
      ctx,
      "outside an aggregate's argument, where no column holds it"
    )
  }
  rec <- r_node_record(e, ctx, st)
  if (rec$level == 1L) {
    return(lean_r_opaque(rec, e, ctx, st))
  }
  if (rec$level == 2L) {
    args <- vapply(
      rec$cols,
      function(c) {
        lean_column(list(kind = "column", name = c, input = ctx$input), ctx)
      },
      ""
    )
    lean_r_declare(st, rec)
    return(sprintf(
      "(%s %s : Option %s)",
      rec$name,
      paste(args, collapse = " "),
      lean_tys(rec$result, st$reading)
    ))
  }
  body <- r_body_columns(
    rec$body,
    stats::setNames(rec$cols, rec$formals),
    ctx$input
  )
  lean_expr(body, ctx, st)
}

lean_r_refuse <- function(e, ctx, where) {
  zt_proof_abort(
    "unsupported",
    sprintf(
      paste(
        "node %d calls R, r(%s, %s), %s; zutable reads an r() node it does",
        "not translate as a function of whole columns (design D18)"
      ),
      ctx$node,
      r_code(e$expr),
      e$type$id %||% "",
      where
    ),
    kind = "r",
    node = ctx$node
  )
}

# A level-1 node: its axiom applied to the scope's columns, bound once per
# scope, and read at the row's position `i`. Inside an aggregate's argument
# (`ctx$group`: `var`, the group's key, and `ty`, its Lean type) it takes
# the key first, so each group's call is its own (D30).
lean_r_opaque <- function(rec, e, ctx, st) {
  sc <- ctx$scope
  if (is.null(sc)) {
    lean_r_refuse(e, ctx, ctx$rwhere %||% "where no column holds it")
  }
  lean_r_declare(st, rec, ctx$group$ty)
  var <- sc$lets[[rec$key]]$var
  if (is.null(var)) {
    var <- sprintf("rc%d", length(sc$lets) + 1L)
    sc$lets[[rec$key]] <- list(var = var, rec = rec, index = ctx$group$var)
  }
  lean_ascribe(sprintf("(ZuProof.rCell %s i)", var), e, st)
}

# The lets of a scope's level-1 columns, on the table `table` of rows of
# `row` (a row structure): one string each, `let rc1 := r1 (...)`, or
# `let rc1 := r1 k (...)` inside an aggregate.
lean_r_lets <- function(sc, table, row) {
  vapply(
    sc$lets,
    function(l) {
      maps <- vapply(
        l$rec$columns,
        function(c) {
          sprintf(
            "(%s.map fun (r : %s) => r.%s)",
            table,
            row$struct,
            row$fields[[c]]
          )
        },
        ""
      )
      paste0(
        "let ",
        l$var,
        " := ",
        paste(c(l$rec$name, l$index, maps), collapse = " ")
      )
    },
    "",
    USE.NAMES = FALSE
  )
}

# Declares a node's Lean constants in the reading, once: a level-1 node's
# axiom (on each reading, at its types, after `index`, the Lean type of a
# group's key, inside an aggregate), a level-2 node's opaque and its axiom
# (on the Float reading; the exact one names the same, generic, ones).
lean_r_declare <- function(st, rec, index = NULL) {
  id <- if (rec$level == 2L) rec$name else rec$key
  if (id %in% st$declared) {
    return(invisible())
  }
  st$declared <- c(st$declared, id)
  if (rec$level == 1L) {
    tys <- sprintf(
      "List (Option %s)",
      lean_tys(c(rec$arg_types, rec$type), st$reading)
    )
    st$rdecls <- c(
      st$rdecls,
      sprintf(
        "/-- `%s`: R code zutable does not model, a function of the whole columns",
        lean_comment(rec$text)
      ),
      if (is.null(index)) {
        "it reads, of a step's input (design D18). Each call is its own axiom (D30). -/"
      } else {
        c(
          "it reads of a group's rows, and of the group's key (design D18). Each call",
          "is its own axiom (D30). -/"
        )
      },
      sprintf(
        "axiom %s : %s",
        rec$name,
        paste(c(index, tys), collapse = " -> ")
      ),
      ""
    )
    return(invisible())
  }
  if (rec$level == 2L && identical(st$reading, "float")) {
    def <- paste0("_root_.", rec$definition)
    st$rdecls <- c(
      st$rdecls,
      sprintf(
        "/-- R's `%s`, which lean_as() says computes `%s` (design 5.6). -/",
        lean_comment(rec$fn),
        rec$definition
      ),
      sprintf("opaque %s : type_of%% @%s := @%s", rec$name, def, def),
      "",
      sprintf(
        "/-- lean_as(): R's `%s` is `%s`, tested on %d inputs before any proof",
        lean_comment(rec$fn),
        rec$definition,
        lean_as_inputs
      ),
      "(design D21). -/",
      sprintf("axiom %s_eq : @%s = @%s", rec$name, rec$name, def),
      ""
    )
  }
  invisible()
}
