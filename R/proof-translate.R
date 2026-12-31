#' The Lean source of a query
#'
#' `lean_source()` translates a `zutable` query into Lean 4, the definition
#' [proof_check()] checks claims about. It builds the query's plan from the schemas
#' of its inputs alone, with [zutable::zt_plan()], before any data exists,
#' and writes one function of the Lean model per plan step and one
#' definition of the model's vocabulary, `ZuProof.Zt`, per vocabulary call.
#' It needs no Lean toolchain.
#'
#' @section The Lean file:
#' The file imports `ZuProof`, the Lean model of `zutable`, and
#' declares, in a namespace named after the query:
#'
#' * `Row1`, `Row2`, ...: one structure per row type, named by the plan node
#'   that makes it (its position in [zutable::zt_plan()]'s `nodes`), with one
#'   `Option` field per column, `none` for `NA`;
#' * `step2`, `step3`, ...: one definition per plan step;
#' * `query`: the query's exact result, its steps in order, which claims
#'   are stated about;
#' * `run`: the query as `zutable` runs it, with no result where `zutable`
#'   raises a value error (an `int32` result out of range, a `cast()` that
#'   cannot represent its value).
#'
#' The namespace is the query's own: a query named after a namespace Lean
#' already declares names in, such as `Id`, `StateT`, `Task`, `Nat` or
#' `Lean`, is refused with an error of class `zutable_proof_unsupported_error`,
#' here and by [proof_claim()], [proof_assume()], [proof_same()] and [proof_check()].
#'
#' A query whose steps compute or carry a `float64` has a second reading,
#' in the namespace `Exact`: the same structures, steps and `query` with
#' `float64` read as exact rationals (`Rat`), and beside it `exactRow1`,
#' ..., which read an input row exactly through the axiom
#' `ZuProof.float64_exact`. It is what [proof_check()] proves claims about
#' `float64` values on. It has no `sqrt()`, `exp()`, `log()` or `^`, and no
#' constant that is not finite: a query with one has no exact reading, and
#' a comment in the file says why.
#'
#' @section r() nodes:
#' An `r()` node calls R code, read as [lean_as()] describes: a function
#' [lean_as()] translates is its Lean definition (the file then needs the
#' modules that define it, which [proof_check()] imports); a function whose body
#' is one expression of `zutable`'s vocabulary is that expression; any
#' other is an `axiom`, a function of the whole columns the node reads
#' (and of the group's key, inside an aggregate), one per call, and the
#' namespace is `noncomputable`. Names are looked up in the query's
#' environment.
#'
#' @section What is translated:
#' The steps `where` (a filter), `select` (a projection) and `select` with
#' aggregates, `by` and `having`, `distinct`, `order` (a stable sort, `NA`
#' last), `limit`, and `zutable::join()` (inner, left, right, full, semi
#' and anti, with each `multiple` and `na_equal`), over columns of type
#' `bool`, `int32`, `string`, `date` and `float64`, grouping, sorting and
#' joining by any of them, and every vocabulary function on those types.
#' A join with `multiple = "error"` has no result in `run` where a row has
#' several matches, as `zutable` raises `zutable_multiple_error` there.
#' The rest is refused with an error of class `zutable_proof_unsupported_error`,
#' which names what was refused: a window (`over()`), an `r()` node not
#' translated where no column holds it (a `by` key, a `having`, a sort
#' key), a column of another type, `cast()` of a `float64` to
#' `string` (`zutable` writes a double's shortest digits, which the model
#' does not), a `date_trunc()` unit other than `"year"`, `"quarter"`,
#' `"month"`, `"week"` and `"day"`, and `upper()` or `lower()` of a
#' constant that is not ASCII, which `zutable` maps as the platform does.
#' A plan of a version zutable does not know is refused with class
#' `zutable_proof_plan_error`. Errors in the query itself are `zutable`'s own,
#' raised by [zutable::zt_plan()].
#'
#' Where `zutable` follows the platform, the Lean source leaves the value
#' unknown to a proof, as an `opaque` function whose code is one way to
#' compute it: `sum()` and `mean()` of numbers, which R adds in
#' `long double` where it has one, and `upper()` and `lower()` of a
#' character beyond ASCII, which follow the locale.
#'
#' @param q The query: a function of its input tables, made of `zutable`
#'   brackets, as [zutable::zt_plan()] takes it.
#' @param schema The schema of the query's input, from [zutable::schema()],
#'   or a list of schemas named by the query's arguments.
#' @return The Lean file, a string of class `zutable_proof_lean_source` that
#'   prints as the file. It is UTF-8: write it with
#'   `writeLines(x, path, useBytes = TRUE)`.
#' @seealso [zutable::zt_plan()] for the plan it translates.
#' @export
#' @examples
#' library(zutable)
#' by_desk <- function(positions) {
#'   positions[pnl > 0L, .(total = sum(pnl), n = count()), by = desk]
#' }
#' lean_source(by_desk, schema(desk = string, pnl = int32))
lean_source <- function(q, schema) {
  call <- sys.call()
  expr <- substitute(q)
  name <- if (is.symbol(expr)) as.character(expr) else "query"
  plan <- lean_plan(q, schema, call)
  structure(
    lean_file(lean_translate(plan, name, env = environment(q))),
    class = "zutable_proof_lean_source"
  )
}

#' @export
print.zutable_proof_lean_source <- function(x, ...) {
  cat(x, sep = "")
  invisible(x)
}

# The plan of the query `q` on `schema`, after the checks of what
# lean_source() takes; zt_plan() checks the rest.
lean_plan <- function(q, schema, call = NULL) {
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
  schemas <- is.list(schema) &&
    !is.object(schema) &&
    length(schema) > 0L &&
    all(vapply(schema, inherits, NA, what = "zutable_schema"))
  if (!inherits(schema, "zutable_schema") && !schemas) {
    zt_proof_abort(
      "type",
      paste(
        "`schema` is a schema from zutable::schema(), or a list of them",
        "named by the query's arguments"
      ),
      .call = call
    )
  }
  zutable::zt_plan(q, schema)
}

# The Lean file of a translation (lean_translate()), importing the user's
# modules `imports` (proof_check(lean = )), with the lines `extra` after it (the
# second queries of proof_same() claims, check_others()). A query whose r()
# nodes lean_as() translates names their definitions, which the file says
# where it does not import them.
lean_file <- function(tr, imports = character(), extra = character()) {
  defs <- unique(unlist(lapply(tr$rnodes, function(rec) {
    if (rec$level == 2L) rec$definition
  })))
  lines <- c(
    sprintf(
      "-- Generated by zutable from the plan of `%s`. Do not edit.",
      lean_comment(tr$query)
    ),
    if (length(defs) && !length(imports)) {
      sprintf(
        "-- It needs the Lean modules that define %s (proof_check()'s `lean`).",
        paste(defs, collapse = ", ")
      )
    },
    "import ZuProof",
    if (length(imports)) sprintf("import %s", imports),
    "",
    "set_option linter.unusedVariables false",
    "",
    tr$decls,
    extra
  )
  paste0(paste(lines, collapse = "\n"), "\n")
}

# Translates a plan of zutable::zt_plan() (version 1) into Lean
# declarations, in a namespace named `name`: the row structures, one step
# per node, `query` and `run` (design §5.2). A fold over the nodes: each
# node's kind has its function, and each vocabulary call its Lean name
# (vocab_lean_match()).
#
# A plan whose steps compute or carry a float64 (or any plan, with `exact`
# TRUE: proof_check() asks for it when a claim computes one) is translated twice
# (design D13, D16): on Float, as zutable runs it, and in the namespace
# `Exact` over Rat, the exact reading, with `exactRow<n>`, which reads an
# input row exactly through `ZuProof.float64_exact`. The exact reading has
# no `run` (it is for proofs) and no sqrt, exp, log, ^ or constant that is
# not finite: a plan with one has none, and says why in a comment (D20).
# Returns a list of
#
# - query: `name`; namespace: its Lean identifier;
# - decls: the lines of the namespace;
# - entries: a data frame of the vocabulary entries the plan calls (entry,
#   args and lean, as in vocab_lean_table);
# - inputs, result: the row structures of the input nodes and of the
#   result (lean_row());
# - exact: NULL, or the exact reading's inputs and result (their `struct`
#   `Exact.Row<n>`) and `maps`, the names of the `exactRow<n>`;
# - exact_refusal: NULL, or the condition (class
#   `zutable_proof_unsupported_error`, kind "exact") saying why a plan with a
#   float64 has no exact reading;
# - rnodes: the plan's r() nodes, as r_resolve() reads them, each once, in
#   order, with its Lean `name` (design §5.6): names in them resolve in
#   `env`, the query's environment, and with none every node is level 1;
# - opaque: whether a node is level 1, an axiom, so that the query has no
#   code to run and its declarations are in a `noncomputable section`;
# - unmodelled: what Lean cannot run as zutable does, so that tier 2 runs
#   in R (D19, D29): "r", a level-1 r() node, and "sum", a sum() or mean(),
#   opaque on Float;
# - checks: whether `run` has a check that can fail (an int32 result, a
#   cast(), a join's multiple = "error"), so that it can give no result.
#
# `shared`, for the second query of proof_same() and proof_same_total() (design §5.4),
# translates the plan in the namespace `<parent>.<name>`, nested in the
# first query's, its inputs the first query's row structures: a list of
# `parent`, the first query's namespace, and `inputs`, the structure of
# each input (`Row<n>`) named by input. Those rows are marked `shared`,
# their `struct` qualified; no structure or `exactRow<n>` is written for
# them.
lean_translate <- function(
  plan,
  name,
  exact = FALSE,
  env = NULL,
  shared = NULL
) {
  version <- if (is.list(plan)) plan$version
  if (!identical(version, 1L)) {
    zt_proof_abort(
      "plan",
      sprintf(
        paste(
          "zutable reads version 1 of zutable's plan (zutable::zt_plan());",
          "this one is version %s"
        ),
        if (is.null(version)) "NULL" else deparse1(version)
      ),
      version = version
    )
  }
  nodes <- plan$nodes
  if (!is.list(nodes) || !length(nodes)) {
    zt_proof_abort("plan", "the plan has no nodes")
  }
  ns <- lean_ident(name, "the query's name")
  if (!is.null(shared)) {
    ns <- paste0(shared$parent, ".", ns)
  } else {
    lean_check_query_name(name)
  }
  # Each r() node's position: a level-1 node is one axiom per call (D30).
  nodes <- r_number(nodes)
  rs <- r_nodes_new(env)
  fl <- lean_reading(nodes, "float", rs, shared)
  ex <- NULL
  refusal <- NULL
  if (isTRUE(exact) || lean_uses_float64(nodes)) {
    ex <- tryCatch(
      lean_reading(nodes, "exact", rs, shared),
      zutable_proof_unsupported_error = function(cnd) {
        if (!identical(cnd$kind, "exact")) {
          stop(cnd)
        }
        refusal <<- cnd
        NULL
      }
    )
  }
  exact <- NULL
  exact_decls <- character()
  if (!is.null(ex)) {
    own <- !vapply(fl$inputs, function(r) isTRUE(r$shared), NA)
    maps <- paste0("exact", vapply(fl$inputs, `[[`, "", "struct"))
    exact_decls <- c(
      "-- The exact reading (design D13, D16): the query over Rat, float64 read",
      "-- as exact rationals, with no rounding, NaN or infinities.",
      "namespace Exact",
      "noncomputable section",
      "",
      ex$rdecls,
      ex$structs,
      ex$steps,
      ex$query,
      "end",
      "",
      "end Exact",
      "",
      unlist(Map(lean_exact_map, fl$inputs[own], maps[own]))
    )
    exact <- list(
      inputs = lapply(ex$inputs, function(r) {
        if (isTRUE(r$shared)) r else lean_exact_struct(r)
      }),
      result = if (isTRUE(ex$result$shared)) {
        ex$result
      } else {
        lean_exact_struct(ex$result)
      },
      maps = maps
    )
  } else if (!is.null(refusal)) {
    exact_decls <- c(
      paste(
        "-- No exact reading:",
        gsub("[\r\n]+", " ", conditionMessage(refusal))
      ),
      ""
    )
  }
  rnodes <- unname(rs$recs)
  opaque <- any(vapply(rnodes, function(r) r$level == 1L, NA))
  unmodelled <- c(
    if (opaque) "r",
    if (any(fl$entries$lean %in% vocab_float_opaque)) "sum"
  )
  decls <- c(
    sprintf("namespace %s", ns),
    "",
    if (opaque) {
      c(
        "-- An r() node is an axiom (design D18): the query has no code to run.",
        "noncomputable section",
        ""
      )
    },
    fl$rdecls,
    fl$structs,
    fl$steps,
    fl$query,
    "/-- The query as zutable runs it: no result where a check of one of its",
    "steps fails, as zutable raises a value error there. -/",
    sprintf(
      "def run %s : Except ZuProof.Failure (ZuProof.Table %s) := do",
      fl$params,
      fl$result$struct
    ),
    fl$run,
    sprintf("  pure t%d", length(nodes)),
    "",
    exact_decls,
    if (opaque) c("end", ""),
    sprintf("end %s", ns)
  )
  list(
    query = name,
    namespace = ns,
    decls = decls,
    entries = fl$entries,
    inputs = fl$inputs,
    result = fl$result,
    exact = exact,
    exact_refusal = refusal,
    rnodes = rnodes,
    opaque = opaque,
    unmodelled = as.character(unmodelled),
    checks = fl$checks
  )
}

# One reading of the plan's nodes: "float", float64 as Float, or "exact",
# as Rat, its r() nodes recorded in `rs` (r_nodes_new()). Returns the lines
# of the r() nodes' declarations, the structures, the steps and `query`,
# the lines of `run`'s body (its checks and steps) and `checks`, whether it
# has a check, the binders of `query`, the entries called, and the row
# structures of the inputs and the result.
lean_reading <- function(
  nodes,
  reading,
  rs = r_nodes_new(NULL),
  shared = NULL
) {
  st <- new.env(parent = emptyenv())
  st$entries <- list()
  st$reading <- reading
  st$rs <- rs
  st$rdecls <- character()
  st$declared <- character()
  rows <- list()
  inputs <- integer()
  structs <- character()
  steps <- character()
  chain <- character()
  run <- character()
  checks <- FALSE
  for (i in seq_along(nodes)) {
    node <- nodes[[i]]
    kind <- node$kind
    if (!identical(as.integer(node$id), i) || !is.character(kind)) {
      zt_proof_abort("plan", sprintf("node %d of the plan is malformed", i))
    }
    if (identical(kind, "input")) {
      rows[[i]] <- lean_row(
        node,
        sprintf("Node %d: a row of the input `%s`.", i, node$name),
        reading
      )
      own <- if (is.character(node$name)) shared$inputs[[node$name]]
      if (is.null(own)) {
        structs <- c(structs, rows[[i]]$decl)
      } else {
        rows[[i]]$struct <- paste0(
          shared$parent,
          if (identical(reading, "exact")) ".Exact." else ".",
          own
        )
        rows[[i]]$shared <- TRUE
      }
      inputs <- c(inputs, i)
      next
    }
    from <- node$inputs
    if (!kind %in% lean_step_kinds) {
      zt_proof_abort(
        "plan",
        sprintf(
          "node %d is of kind `%s`, which version 1 does not have",
          i,
          kind
        )
      )
    }
    arity <- if (identical(kind, "join")) 2L else 1L
    if (
      !is.numeric(from) ||
        length(from) != arity ||
        !all(from %in% seq_len(i - 1L))
    ) {
      zt_proof_abort("plan", sprintf("node %d reads no earlier node", i))
    }
    from <- as.integer(from)
    st$checks <- list(row = character(), group = character())
    s <- switch(
      kind,
      filter = lean_filter(node, rows[[from]], st),
      project = lean_project(node, rows[[from]], st),
      aggregate = lean_aggregate_step(node, rows[[from]], st),
      distinct = lean_distinct(node, rows[[from]], st),
      sort = lean_sort(
        node,
        rows[[from]],
        st,
        lean_select_input(nodes, rows, from)
      ),
      limit = lean_limit(node, rows[[from]]),
      join = lean_join(node, rows[[from[[1L]]]], rows[[from[[2L]]]], st)
    )
    rows[[i]] <- s$row
    structs <- c(structs, s$struct)
    steps <- c(steps, s$step)
    let <- sprintf(
      "  let t%d := step%d %s",
      i,
      i,
      paste0("t", s$reads %||% from, collapse = " ")
    )
    chain <- c(chain, let)
    run <- c(run, s$checks, let)
    checks <- checks || length(s$checks) > 0L
  }
  last <- length(nodes)
  params <- paste(
    sprintf(
      "(t%d : ZuProof.Table %s)",
      inputs,
      vapply(rows[inputs], `[[`, "", "struct")
    ),
    collapse = " "
  )
  out <- rows[[last]]$struct
  entries <- unique(do.call(
    rbind,
    c(
      list(data.frame(
        entry = character(),
        args = character(),
        lean = character(),
        stringsAsFactors = FALSE
      )),
      lapply(st$entries, as.data.frame, stringsAsFactors = FALSE)
    )
  ))
  rownames(entries) <- NULL
  list(
    rdecls = st$rdecls,
    structs = structs,
    steps = steps,
    query = c(
      "/-- The query's exact result: its steps in order. -/",
      sprintf("def query %s : ZuProof.Table %s :=", params, out),
      chain,
      sprintf("  t%d", last),
      ""
    ),
    run = run,
    checks = checks,
    params = params,
    entries = entries,
    inputs = rows[inputs],
    result = rows[[last]]
  )
}

# Whether a step of the plan computes or carries a float64: a column of
# its schema or an expression typed float64. Inputs alone do not count: a
# query that never reads its float64 columns is the same on both readings.
lean_uses_float64 <- function(nodes) {
  has <- function(x) {
    if (!is.list(x)) {
      return(FALSE)
    }
    type <- x[["type"]]
    if (is.list(type) && identical(type[["id"]], "float64")) {
      return(TRUE)
    }
    any(vapply(x, has, NA))
  }
  any(vapply(
    nodes,
    function(n) !identical(n[["kind"]], "input") && has(n),
    NA
  ))
}

# A row structure of the exact reading as the main namespace names it.
lean_exact_struct <- function(row) {
  row$struct <- paste0("Exact.", row$struct)
  row
}

# `exactRow<n>`: an input row read exactly, each float64 through
# `ZuProof.float64_exact`, the other columns as they are.
lean_exact_map <- function(row, map) {
  vals <- ifelse(
    row$types == "float64",
    sprintf("(r.%s.map ZuProof.float64_exact)", row$fields),
    paste0("r.", row$fields)
  )
  c(
    sprintf(
      "/-- A row of `%s` read exactly: each float64 through float64_exact. -/",
      row$struct
    ),
    sprintf(
      "noncomputable def %s (r : %s) : Exact.%s :=",
      map,
      row$struct,
      row$struct
    ),
    sprintf(
      "  %s",
      paste(c(paste0("Exact.", row$struct, ".mk"), vals), collapse = " ")
    ),
    ""
  )
}

# The row structure of a node's schema, with its ZuProof.Row instance on
# the Float reading (`reading`, "float" or "exact"; the exact reading's
# rows are never printed or sampled): a list of the node's id, its name (an
# input's; NA for a step), the structure's name, the Lean field of each
# column, its type and whether it is nullable (named by column), and
# `decl`, its lines.
lean_row <- function(node, doc, reading = "float") {
  id <- node$id
  cols <- node$schema
  names <- vapply(cols, function(c) c$name, "", USE.NAMES = FALSE)
  types <- vapply(
    cols,
    function(c) c$type$id %||% NA_character_,
    "",
    USE.NAMES = FALSE
  )
  for (j in seq_along(types)) {
    lean_check_type(
      types[[j]],
      sprintf("column `%s` of node %d", names[[j]], id)
    )
  }
  nullable <- vapply(
    cols,
    function(c) isTRUE(c$nullable),
    NA,
    USE.NAMES = FALSE
  )
  fields <- lean_fields(names)
  struct <- paste0("Row", id)
  n <- length(cols)
  vars <- paste0("c", seq_len(n))
  columns <- sprintf(
    "    { name := %s, ty := .%s, nullable := %s }",
    vapply(names, lean_string, "", USE.NAMES = FALSE),
    types,
    ifelse(nullable, "true", "false")
  )
  instance <- c(
    sprintf("instance : ZuProof.Row %s where", struct),
    if (n) {
      c("  columns := [", paste0(columns, c(rep(",", n - 1L), "]")))
    } else {
      "  columns := []"
    },
    sprintf(
      "  cells r := [%s]",
      paste(sprintf(".%s r.%s", types, fields), collapse = ", ")
    ),
    "  ofCells",
    sprintf(
      "    | [%s] => some (%s)",
      paste(sprintf(".%s %s", types, vars), collapse = ", "),
      paste(c(paste0(struct, ".mk"), vars), collapse = " ")
    ),
    "    | _ => none",
    ""
  )
  decl <- c(
    sprintf("/-- %s -/", lean_comment(doc)),
    sprintf("structure %s where", struct),
    "  mk ::",
    sprintf("  %s : Option %s", fields, lean_tys(types, reading)),
    "  deriving Repr, BEq",
    "",
    if (identical(reading, "float")) instance
  )
  list(
    id = id,
    name = if (is.character(node$name)) node$name else NA_character_,
    struct = struct,
    fields = stats::setNames(fields, names),
    types = stats::setNames(types, names),
    nullable = stats::setNames(nullable, names),
    decl = decl
  )
}

# A zutable type the model has, or a refusal naming `what`.
lean_check_type <- function(type, what) {
  if (
    !is.character(type) || length(type) != 1L || !type %in% names(lean_types)
  ) {
    zt_proof_abort(
      "unsupported",
      sprintf(
        paste(
          "%s is of type %s, which the Lean model does not have: it has",
          "bool, int32, float64, string and date"
        ),
        what,
        if (is.character(type)) type[[1L]] else "unknown"
      ),
      type = type
    )
  }
  type
}

# The expression context of a row of node `row`: its columns are `r.<field>`.
lean_row_ctx <- function(row, node) {
  list(mode = "row", input = row$id, row = row, node = node)
}

# The lines of a guard: the step's checks evaluated on its input `t<from>`;
# with the rows' positions, after the scope's level-1 columns, when the
# step reads an r() node it does not translate (`sc`, a lean_scope()).
lean_guard_rows <- function(checks, row, sc = NULL) {
  if (!length(checks)) {
    return(character())
  }
  table <- sprintf("t%d", row$id)
  if (!is.null(sc) && length(sc$lets)) {
    return(c(
      paste0("  ", lean_r_lets(sc, table, row)),
      sprintf(
        "  let _ <- ZuProof.guardIdx (fun (i : Nat) (r : %s) => ZuProof.firstFail [%s]) %s",
        row$struct,
        paste(unique(checks), collapse = ", "),
        table
      )
    ))
  }
  sprintf(
    "  let _ <- ZuProof.guard (fun (r : %s) => ZuProof.firstFail [%s]) %s",
    row$struct,
    paste(unique(checks), collapse = ", "),
    table
  )
}

# A step's body over `t`: `fn` (ZuProof.filter, project) of `fun r =>
# body`, or, when it reads a level-1 r() node, the scope's columns bound
# and `fnIdx` of `fun i r => body`.
lean_step_body <- function(fn, body, from, sc) {
  if (!length(sc$lets)) {
    return(sprintf(
      "  ZuProof.%s (fun (r : %s) => %s) t",
      fn,
      from$struct,
      body
    ))
  }
  c(
    paste0("  ", lean_r_lets(sc, "t", from)),
    sprintf(
      "  ZuProof.%sIdx (fun (i : Nat) (r : %s) => %s) t",
      fn,
      from$struct,
      body
    )
  )
}

# `({ f1 := e1, ... } : Row<n>)`, on one line or one field per line.
lean_record <- function(row, texts, indent = NULL) {
  if (!length(texts)) {
    return(sprintf("({} : %s)", row$struct))
  }
  fields <- paste0(unname(row$fields), " := ", texts)
  if (is.null(indent)) {
    return(sprintf("({ %s } : %s)", paste(fields, collapse = ", "), row$struct))
  }
  pad <- strrep(" ", indent)
  paste0(
    "({\n",
    paste0(pad, "  ", fields, collapse = ",\n"),
    "\n",
    pad,
    "} : ",
    row$struct,
    ")"
  )
}

lean_step_head <- function(node, doc, from, to, other = NULL) {
  c(
    sprintf("/-- %s -/", lean_comment(doc)),
    sprintf(
      "@[zuproof] def step%d %s : ZuProof.Table %s :=",
      node$id,
      paste(
        c(
          sprintf("(t : ZuProof.Table %s)", from$struct),
          if (!is.null(other)) sprintf("(u : ZuProof.Table %s)", other$struct)
        ),
        collapse = " "
      ),
      to$struct
    )
  )
}

# where: ZuProof.filter of the predicate; the rows keep their structure.
lean_filter <- function(node, from, st) {
  ctx <- lean_row_ctx(from, node$id)
  ctx$scope <- lean_scope()
  pred <- node$predicate
  if (!identical(pred$type$id, "bool")) {
    zt_proof_abort(
      "plan",
      sprintf("node %d filters on a value that is not bool", node$id)
    )
  }
  text <- lean_expr(pred, ctx, st)
  row <- from
  row$id <- node$id
  list(
    row = row,
    struct = character(),
    step = c(
      lean_step_head(
        node,
        sprintf("Node %d: `where`, the rows whose predicate is TRUE.", node$id),
        from,
        from
      ),
      lean_step_body("filter", text, from, ctx$scope),
      ""
    ),
    checks = lean_guard_rows(st$checks$row, from, ctx$scope)
  )
}

# select: ZuProof.project, one result row per input row.
lean_project <- function(node, from, st) {
  row <- lean_row(
    node,
    sprintf("Node %d: a row of a `select`.", node$id),
    st$reading
  )
  exprs <- node$exprs
  if (!identical(names(exprs), names(row$fields))) {
    zt_proof_abort(
      "plan",
      sprintf("node %d's columns are not its schema's", node$id)
    )
  }
  ctx <- lean_row_ctx(from, node$id)
  ctx$scope <- lean_scope()
  texts <- vapply(exprs, lean_expr, "", ctx = ctx, st = st, USE.NAMES = FALSE)
  list(
    row = row,
    struct = row$decl,
    step = c(
      lean_step_head(
        node,
        sprintf("Node %d: `select`, one row per input row.", node$id),
        from,
        row
      ),
      lean_step_body(
        "project",
        lean_record(row, texts, indent = 4L),
        from,
        ctx$scope
      ),
      ""
    ),
    checks = lean_guard_rows(st$checks$row, from, ctx$scope)
  )
}

# The i-th of n keys of a group, `k` a nested pair when n > 1.
lean_key_access <- function(i, n) {
  if (n == 1L) {
    return("k")
  }
  paste0("k", strrep(".2", i - 1L), if (i < n) ".1" else "")
}

# select with aggregates, by and having (zutable D52, as amended by its
# zutable#123): ZuProof.aggregate and its siblings. A key is read on the input
# rows, the result's other columns on a group (`k`, its key, and `grp`, its
# rows), and having on the result row `o` and the group's rows.
lean_aggregate_step <- function(node, from, st) {
  id <- node$id
  row <- lean_row(
    node,
    sprintf("Node %d: a row of a `select` with aggregates, one per group.", id),
    st$reading
  )
  by <- node$by
  aggs <- node$aggregates
  having <- node$having
  if (!identical(c(names(by), names(aggs)), names(row$fields))) {
    zt_proof_abort("plan", sprintf("node %d's columns are not its schema's", id))
  }
  nk <- length(by)
  rctx <- lean_row_ctx(from, id)
  rctx$rwhere <- "in a `by` key"
  key_types <- vapply(by, function(e) e$type$id %||% NA_character_, "")
  for (j in seq_len(nk)) {
    lean_check_type(
      key_types[[j]],
      sprintf("key `%s` of node %d", names(by)[[j]], id)
    )
  }
  key_texts <- vapply(by, lean_expr, "", ctx = rctx, st = st, USE.NAMES = FALSE)
  key_tys <- sprintf("(Option %s)", lean_tys(key_types, st$reading))
  # The groups of the Float reading's float64 keys are zutable's: NaN one,
  # -0 with 0 (zutable D47). Its key is Zt.key64 of the value, and the
  # result's column the value of the group's first row.
  key_cols <- vapply(seq_len(nk), lean_key_access, "", n = nk)
  float_keys <- key_types == "float64" & identical(st$reading, "float")
  for (j in which(float_keys)) {
    key_cols[[j]] <- sprintf(
      "(ZuProof.Zt.first (grp.map fun (r : %s) => %s) : Option Float)",
      from$struct,
      key_texts[[j]]
    )
    key_texts[[j]] <- sprintf("(ZuProof.Zt.key64 %s)", key_texts[[j]])
    key_tys[[j]] <- "(Option UInt64)"
  }
  kappa <- if (nk) {
    Reduce(function(a, b) sprintf("(Prod %s %s)", a, b), key_tys, right = TRUE)
  }
  key_fun <- sprintf(
    "(fun (r : %s) => %s)",
    from$struct,
    if (nk == 1L) {
      key_texts
    } else {
      sprintf("(%s)", paste(key_texts, collapse = ", "))
    }
  )
  gctx <- list(
    mode = "group",
    input = from$id,
    row = from,
    by = by,
    nk = nk,
    kappa = kappa,
    self = id,
    out = row,
    keys = key_cols,
    having = FALSE,
    node = id
  )
  agg_texts <- vapply(
    aggs,
    lean_expr,
    "",
    ctx = gctx,
    st = st,
    USE.NAMES = FALSE
  )
  texts <- c(key_cols, agg_texts)
  group_checks <- st$checks$group
  h_text <- NULL
  h_checks <- character()
  if (!is.null(having)) {
    if (!identical(having$type$id, "bool")) {
      zt_proof_abort("plan", sprintf("node %d's having is not bool", id))
    }
    st$checks$group <- character()
    st$having_key <- FALSE
    gctx$having <- TRUE
    h_text <- lean_expr(having, gctx, st)
    h_checks <- st$checks$group
    if (isTRUE(st$having_key)) {
      # A level-1 r() node in an aggregate of `having` takes the group's
      # key (D30), which `having` reads off its result row `o`: a float64
      # key as Zt.key64 of its value, the group's first.
      fk <- row$fields[names(by)]
      fk <- ifelse(
        key_types == "float64" & identical(st$reading, "float"),
        sprintf("(ZuProof.Zt.key64 o.%s)", fk),
        paste0("o.", fk)
      )
      h_text <- sprintf(
        "let k : %s := %s; %s",
        kappa,
        if (nk == 1L) fk else sprintf("(%s)", paste(fk, collapse = ", ")),
        h_text
      )
    }
  }
  grp <- sprintf("(grp : List %s)", from$struct)
  row_fun <- if (nk) {
    sprintf("(fun (k : %s) %s => %s)", kappa, grp, lean_record(row, texts, 4L))
  } else {
    sprintf("(fun %s => %s)", grp, lean_record(row, texts, 4L))
  }
  h_fun <- if (!is.null(h_text)) {
    sprintf("(fun (o : %s) %s => %s)", row$struct, grp, h_text)
  }
  fn <- paste0(
    "ZuProof.aggregate",
    if (!nk) "All",
    if (!is.null(h_text)) "Having"
  )
  body <- c(
    paste0("  ", fn),
    if (nk) paste0("    ", key_fun),
    paste0("    ", row_fun),
    if (!is.null(h_fun)) paste0("    ", h_fun),
    "    t"
  )
  doc <- sprintf(
    "Node %d: `select` with aggregates%s%s: one row per %s.",
    id,
    if (nk) ", `by`" else "",
    if (!is.null(having)) " and `having`" else "",
    if (nk) "group" else "table, also an empty one,"
  )
  # The group-level checks: on each group, with `o` its result row where
  # having reads it.
  checks <- unique(c(group_checks, h_checks))
  group_guard <- if (length(checks)) {
    lets <- c(
      if (nk) c("let k := p.1", "let grp := p.2"),
      if (length(h_checks)) {
        sprintf("let o : %s := %s", row$struct, lean_record(row, texts))
      }
    )
    sprintf(
      "  let _ <- ZuProof.guard (fun %s => %sZuProof.firstFail [%s]) %s",
      if (nk) sprintf("(p : Prod %s (List %s))", kappa, from$struct) else grp,
      if (length(lets)) paste0(lets, "; ", collapse = "") else "",
      paste(checks, collapse = ", "),
      if (nk) {
        sprintf("(ZuProof.groups %s t%d)", key_fun, from$id)
      } else {
        sprintf("[t%d]", from$id)
      }
    )
  }
  list(
    row = row,
    struct = row$decl,
    step = c(lean_step_head(node, doc, from, row), body, ""),
    checks = c(lean_guard_rows(st$checks$row, from), group_guard)
  )
}

# The plan's step kinds, version 1.
lean_step_kinds <- c(
  "filter",
  "project",
  "aggregate",
  "distinct",
  "sort",
  "limit",
  "join"
)

# A row's columns as a key, `r.<field>`, each float64 on the Float reading
# as Zt.key64 (zutable compares them as identical() does: NaN with NaN, -0
# with 0, NA apart): one term, or a tuple.
lean_key_terms <- function(row, names, reading, var = "r") {
  terms <- paste0(var, ".", unname(row$fields[names]))
  float <- unname(row$types[names]) == "float64" & identical(reading, "float")
  terms[float] <- sprintf("(ZuProof.Zt.key64 %s)", terms[float])
  terms
}

lean_tuple <- function(terms) {
  if (!length(terms)) {
    return("()")
  }
  if (length(terms) == 1L) {
    terms
  } else {
    sprintf("(%s)", paste(terms, collapse = ", "))
  }
}

# A step whose rows keep their input's structure: distinct, sort, limit.
lean_same_row <- function(node, from) {
  if (!identical(names(node$schema), names(from$fields))) {
    zt_proof_abort(
      "plan",
      sprintf("node %d's columns are not its input's", node$id)
    )
  }
  row <- from
  row$id <- node$id
  row
}

# distinct (zutable §5.3): ZuProof.distinct of the row's columns.
lean_distinct <- function(node, from, st) {
  row <- lean_same_row(node, from)
  key <- lean_tuple(lean_key_terms(from, names(from$fields), st$reading))
  list(
    row = row,
    struct = character(),
    step = c(
      lean_step_head(
        node,
        sprintf(
          "Node %d: `distinct`, the first of each distinct row.",
          node$id
        ),
        from,
        from
      ),
      sprintf("  ZuProof.distinct (fun (r : %s) => %s) t", from$struct, key),
      ""
    ),
    checks = character()
  )
}

# The row of a select's input, when node `from` (a sort's input) is a
# select: a sort key may read a column the select left out from there.
lean_select_input <- function(nodes, rows, from) {
  node <- nodes[[from]]
  if (identical(node$kind, "project") && length(node$inputs) == 1L) {
    rows[[as.integer(node$inputs)]]
  }
}

# sort (zutable §5.3, §8.4): ZuProof.sort by a tuple of the keys, compared
# by ZuProof.lex of one ZuProof.keyCmp per key, NA last; or, when a key
# reads a column the select before it left out, ZuProof.sortZip of the
# select's input `u` and its result `t`. A key's checks are the step's.
lean_sort <- function(node, from, st, alt = NULL) {
  id <- node$id
  row <- lean_same_row(node, from)
  keys <- node$keys
  if (!is.list(keys) || !length(keys)) {
    zt_proof_abort("plan", sprintf("node %d sorts by no key", id))
  }
  ctx <- lean_row_ctx(from, id)
  ctx$alt <- alt
  ctx$flags <- new.env(parent = emptyenv())
  ctx$rwhere <- "in a sort key"
  texts <- character()
  types <- character()
  desc <- logical()
  for (k in keys) {
    e <- if (is.list(k)) k$expr
    if (
      !is.list(e) ||
        !is.logical(k$desc) ||
        length(k$desc) != 1L ||
        is.na(k$desc)
    ) {
      zt_proof_abort("plan", sprintf("node %d has a malformed sort key", id))
    }
    type <- lean_check_type(
      lean_type_of(e),
      sprintf("a sort key of node %d", id)
    )
    texts <- c(texts, lean_expr(e, ctx, st))
    types <- c(types, type)
    desc <- c(desc, k$desc)
  }
  n <- length(texts)
  acc <- vapply(seq_len(n), lean_key_access, "", n = n)
  kappa <- Reduce(
    function(a, b) sprintf("(Prod %s %s)", a, b),
    sprintf("(Option %s)", lean_tys(types, st$reading)),
    right = TRUE
  )
  cmp <- sprintf(
    "(fun (a b : %s) => ZuProof.lex [%s])",
    kappa,
    paste(
      sprintf(
        "ZuProof.keyCmp %s %s %s",
        ifelse(desc, "true", "false"),
        sub("^k", "a", acc),
        sub("^k", "b", acc)
      ),
      collapse = ", "
    )
  )
  zip <- isTRUE(ctx$flags$alt)
  doc <- sprintf(
    "Node %d: `order`, stable, NA last%s.",
    id,
    if (zip) ", by keys read from the select's input" else ""
  )
  checks <- unique(st$checks$row)
  if (!zip) {
    return(list(
      row = row,
      struct = character(),
      step = c(
        lean_step_head(node, doc, from, from),
        sprintf(
          "  ZuProof.sort (fun (r : %s) => %s)",
          from$struct,
          lean_tuple(texts)
        ),
        paste0("    ", cmp),
        "    t",
        ""
      ),
      checks = lean_guard_rows(checks, from)
    ))
  }
  guard <- if (length(checks)) {
    sprintf(
      paste0(
        "  let _ <- ZuProof.guard (fun (p : Prod %s %s) => let u := p.1; ",
        "let r := p.2; ZuProof.firstFail [%s]) (t%d.zip t%d)"
      ),
      alt$struct,
      from$struct,
      paste(checks, collapse = ", "),
      alt$id,
      from$id
    )
  }
  list(
    row = row,
    struct = character(),
    step = c(
      lean_step_head(node, doc, from, from, other = alt),
      sprintf(
        "  ZuProof.sortZip (fun (u : %s) (r : %s) => %s)",
        alt$struct,
        from$struct,
        lean_tuple(texts)
      ),
      paste0("    ", cmp),
      "    u t",
      ""
    ),
    checks = guard,
    reads = c(from$id, alt$id)
  )
}

# limit (zutable §5.3): ZuProof.limit of the first n rows; limitAll for
# limit = Inf.
lean_limit <- function(node, from) {
  row <- lean_same_row(node, from)
  n <- node$n
  ok <- is.numeric(n) &&
    length(n) == 1L &&
    !is.na(n) &&
    n >= 0 &&
    (is.infinite(n) || n == trunc(n))
  if (!ok) {
    zt_proof_abort(
      "plan",
      sprintf("node %d's limit is not a whole number of rows", node$id)
    )
  }
  body <- if (is.infinite(n)) {
    "  ZuProof.limitAll t"
  } else {
    sprintf("  ZuProof.limit %s t", zt_c_format(n, "%.0f"))
  }
  list(
    row = row,
    struct = character(),
    step = c(
      lean_step_head(
        node,
        sprintf(
          "Node %d: `limit`, %s.",
          node$id,
          if (is.infinite(n)) "every row" else "the first rows"
        ),
        from,
        from
      ),
      body,
      ""
    ),
    checks = character()
  )
}

lean_join_hows <- c("inner", "left", "right", "full", "semi", "anti")
lean_join_multiples <- c("all", "first", "last", "error")

# join() (zutable §10, D54): ZuProof.joinInner and its siblings of the
# key functions, an Option of the key columns (none, matching nothing, for
# a row with a missing key under na_equal = FALSE), and the result row of
# a pair (`f`), of a row of x alone (`fx`) and of a row of y alone (`fy`,
# x's keys from y). The result's columns are x's, then y's but its keys,
# a name both have suffixed, as zutable names them.
lean_join <- function(node, x, y, st) {
  id <- node$id
  bad <- function(what) {
    zt_proof_abort("plan", sprintf("node %d is a join %s", id, what))
  }
  on <- node$on
  how <- node$how
  multiple <- node$multiple
  na_equal <- node$na_equal
  suffix <- node$suffix
  if (
    !is.list(on) ||
      !is.character(on$x) ||
      !is.character(on$y) ||
      !length(on$x) ||
      length(on$x) != length(on$y) ||
      !all(on$x %in% names(x$fields)) ||
      !all(on$y %in% names(y$fields)) ||
      anyDuplicated(on$x) ||
      anyDuplicated(on$y)
  ) {
    bad("whose keys are not columns of its inputs, paired")
  }
  if (
    !is.character(how) ||
      length(how) != 1L ||
      !how %in% lean_join_hows ||
      !is.character(multiple) ||
      length(multiple) != 1L ||
      !multiple %in% lean_join_multiples ||
      !is.logical(na_equal) ||
      length(na_equal) != 1L ||
      is.na(na_equal) ||
      !(is.null(suffix) || (is.character(suffix) && length(suffix) == 2L))
  ) {
    bad("with `how`, `multiple`, `na_equal` or `suffix` it does not take")
  }
  if (!identical(unname(x$types[on$x]), unname(y$types[on$y]))) {
    bad("on keys of different types")
  }
  keys_of <- function(row, cols) {
    terms <- lean_key_terms(row, cols, st$reading)
    tuple <- lean_tuple(terms)
    if (na_equal) {
      return(sprintf("(fun (r : %s) => some %s)", row$struct, tuple))
    }
    sprintf(
      "(fun (r : %s) => if %s then some %s else none)",
      row$struct,
      paste(
        sprintf("r.%s.isSome", unname(row$fields[cols])),
        collapse = " && "
      ),
      tuple
    )
  }
  kx <- keys_of(x, on$x)
  ky <- keys_of(y, on$y)
  m <- paste0("ZuProof.Multiple.", multiple)
  x_cols <- names(x$fields)
  if (how %in% c("semi", "anti")) {
    if (!identical(names(node$schema), x_cols)) {
      bad("whose columns are not x's")
    }
    row <- x
    row$id <- id
    fn <- if (identical(how, "semi")) "joinSemi" else "joinAnti"
    return(list(
      row = row,
      struct = character(),
      step = c(
        lean_step_head(
          node,
          sprintf("Node %d: `join()`, how = \"%s\": rows of x.", id, how),
          x,
          x,
          other = y
        ),
        sprintf("  ZuProof.%s", fn),
        paste0("    ", c(kx, ky)),
        "    t u",
        ""
      ),
      checks = character(),
      reads = c(x$id, y$id)
    ))
  }
  y_rest <- setdiff(names(y$fields), on$y)
  clash <- intersect(x_cols, y_rest)
  if (length(clash) && is.null(suffix)) {
    bad("whose columns clash, with no suffix")
  }
  x_names <- ifelse(x_cols %in% clash, paste0(x_cols, suffix[[1L]]), x_cols)
  y_names <- ifelse(y_rest %in% clash, paste0(y_rest, suffix[[2L]]), y_rest)
  if (!identical(names(node$schema), c(x_names, y_names))) {
    bad("whose columns are not those zutable names")
  }
  row <- lean_row(
    node,
    sprintf("Node %d: a row of a `join()`.", id),
    st$reading
  )
  if (
    !identical(unname(row$types), unname(c(x$types[x_cols], y$types[y_rest])))
  ) {
    bad("whose columns' types are not its inputs'")
  }
  xf <- paste0("r.", unname(x$fields[x_cols]))
  yf <- paste0("s.", unname(y$fields[y_rest]))
  none_x <- rep("none", length(x_cols))
  none_y <- rep("none", length(y_rest))
  # A row of y alone takes x's key columns from its own keys (D54).
  from_y <- none_x
  ki <- match(x_cols, on$x)
  from_y[!is.na(ki)] <- paste0("s.", unname(y$fields[on$y[ki[!is.na(ki)]]]))
  rec <- function(texts) lean_record(row, texts, indent = 6L)
  f <- sprintf(
    "(fun (r : %s) (s : %s) => %s)",
    x$struct,
    y$struct,
    rec(c(xf, yf))
  )
  fx <- sprintf("(fun (r : %s) => %s)", x$struct, rec(c(xf, none_y)))
  fy <- sprintf("(fun (s : %s) => %s)", y$struct, rec(c(from_y, yf)))
  fn <- switch(
    how,
    inner = "joinInner",
    left = "joinLeft",
    right = "joinRight",
    full = "joinFull"
  )
  args <- c(
    kx,
    ky,
    f,
    if (how %in% c("left", "full")) fx,
    if (how %in% c("right", "full")) fy
  )
  checks <- if (identical(multiple, "error")) {
    if (identical(how, "right")) {
      sprintf(
        "  let _ <- ZuProof.guardMultiple %s %s t%d t%d",
        ky,
        kx,
        y$id,
        x$id
      )
    } else {
      sprintf(
        "  let _ <- ZuProof.guardMultiple %s %s t%d t%d",
        kx,
        ky,
        x$id,
        y$id
      )
    }
  }
  list(
    row = row,
    struct = row$decl,
    step = c(
      lean_step_head(
        node,
        sprintf(
          "Node %d: `join()`, how = \"%s\", multiple = \"%s\", na_equal = %s.",
          id,
          how,
          multiple,
          if (na_equal) "TRUE" else "FALSE"
        ),
        x,
        row,
        other = y
      ),
      sprintf("  ZuProof.%s %s", fn, m),
      paste0("    ", args),
      "    t u",
      ""
    ),
    checks = checks,
    reads = c(x$id, y$id)
  )
}

# The Lean term of an expression in a context: a row's (`r`) or a group's
# (`k`, `grp` and, in having, `o`).
lean_expr <- function(e, ctx, st) {
  kind <- if (is.list(e) && is.character(e$kind)) e$kind else ""
  switch(
    kind,
    column = lean_column(e, ctx),
    literal = lean_literal(e, st),
    call = lean_call(e, ctx, st),
    window = zt_proof_abort(
      "unsupported",
      sprintf(
        "node %d computes a window, over(), which is not in the Lean model",
        ctx$node
      ),
      kind = "window",
      node = ctx$node
    ),
    r = lean_r(e, ctx, st),
    zt_proof_abort(
      "plan",
      sprintf(
        "node %d has an expression of kind `%s`, which version 1 does not have",
        ctx$node,
        kind
      )
    )
  )
}

lean_column <- function(e, ctx) {
  input <- as.integer(e$input)
  name <- e$name
  if (identical(ctx$mode, "row")) {
    f <- if (identical(input, ctx$input)) unname(ctx$row$fields[name])
    alt <- ctx$alt
    if (
      (is.null(f) || is.na(f)) &&
        !is.null(alt) &&
        (identical(input, alt$id) || identical(input, ctx$input))
    ) {
      # A sort key reads a column the bracket's select left out from the
      # select's input, `u` (zt_plan()'s documentation, zutable §5.3).
      g <- unname(alt$fields[name])
      if (!is.na(g)) {
        ctx$flags$alt <- TRUE
        return(paste0("u.", g))
      }
    }
    if (is.null(f) || is.na(f)) {
      zt_proof_abort(
        "plan",
        sprintf(
          "node %d reads a column `%s` its input does not have",
          ctx$node,
          name
        )
      )
    }
    return(paste0("r.", f))
  }
  if (isTRUE(ctx$having) && identical(input, ctx$self)) {
    f <- unname(ctx$out$fields[name])
    if (is.na(f)) {
      zt_proof_abort(
        "plan",
        sprintf(
          "node %d's having reads a column `%s` it does not have",
          ctx$node,
          name
        )
      )
    }
    return(paste0("o.", f))
  }
  key <- which(vapply(
    ctx$by,
    function(b) {
      identical(b$kind, "column") &&
        identical(b$name, name) &&
        identical(as.integer(b$input), ctx$input)
    },
    NA
  ))
  if (!identical(input, ctx$input) || !length(key)) {
    zt_proof_abort(
      "plan",
      sprintf(
        "node %d reads `%s` outside an aggregate, and it is not a key",
        ctx$node,
        name
      )
    )
  }
  ctx$keys[[key[[1L]]]]
}

lean_literal <- function(e, st) {
  type <- lean_check_type(e$type$id %||% NA_character_, "a constant")
  if (length(e$value) != 1L) {
    zt_proof_abort("plan", "a constant is not one value")
  }
  lean_option(e$value, type, st$reading)
}

lean_type_of <- function(e) {
  t <- if (is.list(e)) e$type$id
  if (is.character(t) && length(t) == 1L) t else NA_character_
}

# The Lean name of a call, or a refusal naming the call; on the exact
# reading, a refusal (kind "exact") of a definition only Float has.
lean_match <- function(fn, types, ctx, st) {
  m <- vocab_lean_match(fn, types)
  if (is.null(m)) {
    lean_refuse_call(fn, types, ctx)
  }
  if (identical(st$reading, "exact") && m$lean %in% vocab_float_only) {
    zt_proof_abort(
      "unsupported",
      sprintf(
        paste(
          "node %d calls `%s`, which has no exact reading: its value needs",
          "the real numbers, not the rationals (design D20)"
        ),
        ctx$node,
        fn
      ),
      kind = "exact",
      fn = fn,
      node = ctx$node
    )
  }
  m
}

# A call's term, ascribed when it is a float64, whose reading Lean then
# never has to infer.
lean_ascribe <- function(text, e, st) {
  if (!identical(lean_type_of(e), "float64")) {
    return(text)
  }
  sprintf("(%s : Option %s)", text, lean_tys("float64", st$reading))
}

lean_refuse_call <- function(fn, types, ctx) {
  zt_proof_abort(
    "unsupported",
    sprintf(
      paste(
        "node %d calls `%s` on (%s), which the Lean model does not have:",
        "it has the vocabulary on bool, int32, float64, string and date"
      ),
      ctx$node,
      fn,
      paste(types, collapse = ", ")
    ),
    kind = "call",
    fn = fn,
    node = ctx$node
  )
}

lean_entry <- function(st, m) {
  st$entries[[length(st$entries) + 1L]] <- m[c("entry", "args", "lean")]
}

lean_check <- function(st, ctx, text) {
  st$checks[[ctx$mode]] <- c(st$checks[[ctx$mode]], text)
}

# Whether an expression holds a string constant that is not ASCII.
lean_non_ascii <- function(e) {
  if (identical(e$kind, "literal") && is.character(e$value)) {
    return(any(vapply(
      e$value,
      function(s) !is.na(s) && any(lean_code_points(s) > 127L),
      NA
    )))
  }
  if (identical(e$kind, "call")) {
    return(any(vapply(e$args, lean_non_ascii, NA)))
  }
  FALSE
}

lean_call <- function(e, ctx, st) {
  fn <- e$fn
  args <- e$args
  types <- vapply(args, lean_type_of, "", USE.NAMES = FALSE)
  if (fn %in% vocab_aggregates) {
    return(lean_aggregate_call(e, ctx, st, types))
  }
  sub <- function(a) lean_expr(a, ctx, st)
  if (identical(fn, "case")) {
    n <- e$conditions
    if (!is.numeric(n) || length(args) != 2L * n + 1L) {
      zt_proof_abort("plan", sprintf("node %d has a malformed case()", ctx$node))
    }
    m <- lean_match(fn, types, ctx, st)
    if (!isTRUE(e$type$id %in% vocab_lean_types)) {
      lean_refuse_call(fn, types, ctx)
    }
    a <- vapply(args, sub, "", USE.NAMES = FALSE)
    arms <- sprintf("(%s, %s)", a[seq_len(n)], a[n + seq_len(n)])
    lean_entry(st, m)
    return(lean_ascribe(
      sprintf(
        "(%s [%s] %s)",
        m$lean,
        paste(arms, collapse = ", "),
        a[[length(a)]]
      ),
      e,
      st
    ))
  }
  if (identical(fn, "%in%")) {
    if (length(args) != 2L || !identical(args[[2L]]$kind, "literal")) {
      zt_proof_abort("plan", sprintf("node %d has a malformed %%in%%", ctx$node))
    }
    t <- types[[1L]]
    if (!isTRUE(t %in% vocab_lean_types)) {
      lean_refuse_call(fn, types, ctx)
    }
    set <- args[[2L]]$value
    if (anyNA(set)) {
      zt_proof_abort(
        "unsupported",
        sprintf("node %d tests %%in%% a set that holds NA", ctx$node),
        kind = "call",
        fn = fn,
        node = ctx$node
      )
    }
    m <- lean_match(fn, types, ctx, st)
    vals <- vapply(
      seq_along(set),
      function(i) lean_value(set[i], t, st$reading),
      ""
    )
    lean_entry(st, m)
    return(sprintf(
      "(%s %s ([%s] : List %s))",
      m$lean,
      sub(args[[1L]]),
      paste(vals, collapse = ", "),
      lean_tys(t, st$reading)
    ))
  }
  if (identical(fn, "cast")) {
    from <- types[[1L]]
    to <- e$type$id
    if (length(args) != 1L || !isTRUE(to %in% vocab_casts[[from]])) {
      zt_proof_abort(
        "unsupported",
        sprintf(
          "node %d casts %s to %s, which the Lean model does not have",
          ctx$node,
          from,
          paste(to, collapse = "")
        ),
        kind = "call",
        fn = fn,
        node = ctx$node
      )
    }
    m <- lean_match(fn, types, ctx, st)
    x <- sub(args[[1L]])
    fails <- (identical(from, "string") && !identical(to, "string")) ||
      (identical(from, "float64") && identical(to, "int32"))
    if (fails) {
      lean_check(
        st,
        ctx,
        sprintf("ZuProof.Zt.castFail %s %s", lean_tys(to, st$reading), x)
      )
    }
    lean_entry(st, m)
    return(sprintf("(%s %s : Option %s)", m$lean, x, lean_tys(to, st$reading)))
  }
  m <- lean_match(fn, types, ctx, st)
  if (identical(fn, "date_trunc")) {
    unit <- args[[1L]]
    ok <- identical(unit$kind, "literal") &&
      is.character(unit$value) &&
      length(unit$value) == 1L &&
      isTRUE(unit$value %in% vocab_date_units)
    if (!ok) {
      zt_proof_abort(
        "unsupported",
        sprintf(
          paste(
            "node %d calls date_trunc() with a unit other than %s,",
            "which the Lean model does not have"
          ),
          ctx$node,
          paste0("\"", vocab_date_units, "\"", collapse = ", ")
        ),
        kind = "call",
        fn = fn,
        node = ctx$node
      )
    }
    lean_entry(st, m)
    text <- sprintf(
      "(%s ZuProof.Zt.DateUnit.%s %s)",
      m$lean,
      unit$value,
      sub(args[[2L]])
    )
    # The first day of a year, quarter, month or week can come before the
    # earliest date zutable holds (design D38); a day is the date itself.
    if (!identical(unit$value, "day")) {
      lean_check(st, ctx, paste("ZuProof.Zt.dateFail", text))
    }
    return(text)
  }
  if (fn %in% c("upper", "lower") && any(vapply(args, lean_non_ascii, NA))) {
    zt_proof_abort(
      "unsupported",
      sprintf(
        paste(
          "node %d calls %s() on a string that is not ASCII, which zutable",
          "maps as the platform does; the Lean model maps ASCII letters"
        ),
        ctx$node,
        fn
      ),
      kind = "call",
      fn = fn,
      node = ctx$node
    )
  }
  a <- vapply(args, sub, "", USE.NAMES = FALSE)
  if (isTRUE(m$widen)) {
    # An int32 operand of a float64 signature, widened as zutable does.
    wide <- types == "int32"
    a[wide] <- sprintf(
      "(ZuProof.Zt.widen %s : Option %s)",
      a[wide],
      lean_tys("float64", st$reading)
    )
  }
  text <- if (endsWith(m$args, "...")) {
    sprintf("(%s [%s])", m$lean, paste(a, collapse = ", "))
  } else {
    sprintf("(%s %s)", m$lean, paste(a, collapse = " "))
  }
  lean_entry(st, m)
  if (m$lean %in% vocab_int32_checked) {
    lean_check(st, ctx, paste("ZuProof.Zt.int32Fail", text))
  }
  if (m$lean %in% vocab_date_checked) {
    lean_check(st, ctx, paste("ZuProof.Zt.dateFail", text))
  }
  lean_ascribe(text, e, st)
}

# An aggregate of a group: its argument read on each of the group's rows.
lean_aggregate_call <- function(e, ctx, st, types) {
  if (!identical(ctx$mode, "group")) {
    zt_proof_abort(
      "plan",
      sprintf("node %d calls the aggregate `%s` on a row", ctx$node, e$fn)
    )
  }
  m <- lean_match(e$fn, types, ctx, st)
  if (length(e$args) > 1L) {
    zt_proof_abort(
      "plan",
      sprintf("node %d calls `%s` with more than one argument", ctx$node, e$fn)
    )
  }
  text <- if (!length(e$args)) {
    sprintf("(%s grp)", m$lean)
  } else {
    rctx <- lean_row_ctx(ctx$row, ctx$node)
    rctx$scope <- lean_scope()
    if (isTRUE(ctx$nk > 0L)) {
      # A level-1 r() node here is evaluated per group: its axiom takes the
      # group's key (D30).
      rctx$group <- list(var = "k", ty = ctx$kappa)
    }
    before <- length(st$checks$row)
    arg <- lean_expr(e$args[[1L]], rctx, st)
    lets <- rctx$scope$lets
    if (length(lets) && isTRUE(ctx$having) && isTRUE(ctx$nk > 0L)) {
      st$having_key <- TRUE
    }
    if (!length(lets)) {
      sprintf("(%s (grp.map fun (r : %s) => %s))", m$lean, ctx$row$struct, arg)
    } else {
      # A level-1 r() node reads the group's columns (design D18): bound
      # on the group, read at each row's position in it, and so are the
      # checks of the argument, which move to the group's.
      bind <- paste0(
        lean_r_lets(rctx$scope, "grp", ctx$row),
        "; ",
        collapse = ""
      )
      added <- st$checks$row[seq_len(length(st$checks$row) - before) + before]
      st$checks$row <- st$checks$row[seq_len(before)]
      if (length(added)) {
        st$checks$group <- c(
          st$checks$group,
          sprintf(
            paste0(
              "(%sgrp.zipIdx.findSome? fun (x : %s \u00d7 Nat) => ",
              "let i := x.2; let r := x.1; ZuProof.firstFail [%s])"
            ),
            bind,
            ctx$row$struct,
            paste(unique(added), collapse = ", ")
          )
        )
      }
      sprintf(
        "(%s (%sgrp.mapIdx fun (i : Nat) (r : %s) => %s))",
        m$lean,
        bind,
        ctx$row$struct,
        arg
      )
    }
  }
  lean_entry(st, m)
  lean_ascribe(text, e, st)
}
