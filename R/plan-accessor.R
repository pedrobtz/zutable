# The plan accessor (design D65). zt_plan() calls a query, a function of its
# input tables, on tables of no rows that carry an `input` record, with
# zt_state$planning set: the bracket then plans each statement and skips its
# execution, and join() records itself (it keeps no record otherwise). The
# record the result carries (R/plan.R, D51) is then copied into the
# documented, versioned shape, which does not change when the internal
# record does.

#' The typed plan of a query
#'
#' `zt_plan()` returns the plan of a query as a list: its steps in order, each
#' with the typed expressions it evaluates, by their names in the
#' [vocabulary], and the schema of its result. The plan is built from the
#' schemas of the query's inputs alone, before any data exists, so it is
#' the plan the query has on every table of those schemas. The list is a
#' copy in a documented shape with a version, so that a program reading it
#' can refuse a shape it does not know. [explain()] prints the plan that
#' made a table; `zt_plan()` returns the plan a query will have.
#'
#' @section The query:
#' A query is a function whose arguments are its input tables, made of
#' brackets and [join()]: `function(x) x[a > 1, .(a, b)]`, or
#' `function(x, y) join(x, y, on = id)[, .(id, total = px * qty)]`.
#' `zt_plan()` calls it once, with a table of no rows for each input, and
#' records what it does. No clause is evaluated: each is typed and
#' planned, and an `r()` expression is not run.
#'
#' Anything else done to a table is refused as a `zutable_syntax_error`: a
#' value form such as `x[1:2, ]`, an update, a replacement such as
#' `x$a <- 1`, a block in `select`, a base function such as `head()` or
#' `rbind()`, a table that is not one of the inputs, or a result that is
#' not a table. A function whose brackets depend on its data, as in
#' `if (nrow(x)) ...`, is planned as it runs on no rows.
#'
#' @section The plan:
#' The plan is a list of two elements:
#'
#' * `version`, the integer `1L`. The version changes when an element is
#'   removed, renamed or given another meaning, or when a node or an
#'   expression of a new kind can occur.
#' * `nodes`, a list of nodes in which each node comes after the nodes it
#'   reads. The last is the query's result.
#'
#' Every node is a list of
#'
#' * `id`, its position in `nodes`;
#' * `kind`, one of the kinds below;
#' * `inputs`, the ids of the nodes it reads: none for `input`, two for
#'   `join` (`x`, then `y`) and one for the others;
#' * `schema`, the schema of its result: a list with one element per
#'   column, in order and named by the columns, each a list of `name`,
#'   `type` and `nullable` (whether the column may hold a missing value);
#'
#' and the fields of its kind:
#'
#' * `input`: an input table; `name` is the argument it is passed as. An
#'   input read twice is one node.
#' * `filter`: the rows for which `predicate`, a `bool` expression, is
#'   `TRUE` (`where`).
#' * `project`: one row per row of its input; `exprs`, a list named by the
#'   result's columns, gives each one (`select`).
#' * `aggregate`: one row per group of the keys `by`, a list of
#'   expressions named by the key columns (empty for a one-row summary);
#'   `aggregates`, named likewise, gives the other columns, each an
#'   expression of aggregates and keys. `having`, a `bool` expression or
#'   `NULL`, keeps the groups for which it is `TRUE`. The keys come first
#'   in the result.
#' * `distinct`: one of each distinct row.
#' * `sort`: the rows in the order of `keys`, a list of keys, each a list
#'   of `expr`, an expression, and `desc`, `TRUE` for a descending key.
#' * `limit`: the first `n` rows, `n` a double.
#' * `join`: [join()] of its two inputs. `on` is a list of `x` and `y`, the
#'   key columns of each, paired by position; `how`, `multiple`,
#'   `na_equal` and `suffix` are `join()`'s arguments.
#'
#' Row order follows the design's rules: kept by every node but `sort`,
#' which is stable with missing values last, and `aggregate`, whose groups
#' come in order of first appearance.
#'
#' @section Expressions:
#' An expression is a list of `kind`, the fields of its kind, then `type`
#' and `nullable`, those of its value:
#'
#' * `column`: the column `name` of the result of node `input`, an id.
#'   That node is the input of the node holding the expression, except
#'   that `having` reads a column outside its aggregates' arguments from
#'   the aggregate's own result (the aggregate's node), and a `sort` reads
#'   a column a `project` left out from the project's input.
#' * `literal`: the constant `value`, an R vector of the type. The set of
#'   `%in%` is one literal of several values.
#' * `call`: the vocabulary function `fn`, by its name in [vocabulary]
#'   (`+`, `sum`, `case`, `cast`, ...), applied to `args`, a list of
#'   expressions. A `case` call's `args` are its conditions, then their
#'   values, then the default, and its `conditions` counts the conditions.
#'   A `cast` call's target type is its `type`.
#' * `window`: `over()`, the call `aggregate` computed over the rows that
#'   share the values of `by`, a list of expressions, and given to each of
#'   them.
#' * `r`: the `r()` escape: `expr`, the R expression unevaluated, and
#'   `columns`, the names of the input columns it mentions. Its value is
#'   opaque to the plan.
#'
#' @section Types:
#' A type is a list whose `id` is a type's name in [schema()], followed by
#' the parameters its kind takes: `unit` and `tz` (`NULL` for a time
#' without a zone) for `timestamp`, `precision` and `scale` for `decimal`,
#' `levels` for `enum`, `value`, the element type, for `list`, `fields`, in
#' the shape of a node's `schema`, for `struct`, `class` for `r_class`, and
#' `name` and `storage`, its storage type, for `extension`. Types that
#' another package holds, such as `int64`, need it installed to be planned,
#' as they do to be used.
#'
#' @param x The query: a function of its input tables, made of brackets
#'   and [join()].
#' @param schema The schema of the input, from [schema()], for a query of
#'   one table; for several, a list of schemas named by the function's
#'   arguments.
#' @return A list of `version` and `nodes`, as described above.
#' @seealso [explain()] for the plan that made a table.
#' @export
#' @examples
#' q <- function(x) x[px > 10, .(id, notional = px * qty), order = desc(notional)]
#' p <- zt_plan(q, schema(id = not_null(int32), px = float64, qty = int32))
#' p$version
#' vapply(p$nodes, function(n) n$kind, "")
#' p$nodes[[3]]$exprs$notional$fn
#'
#' orders <- schema(id = int32, customer = int32)
#' people <- schema(customer_id = int32, name = string)
#' q2 <- function(o, p) join(o, p, on = .(customer == customer_id))[, .(id, name)]
#' p2 <- zt_plan(q2, list(o = orders, p = people))
#' p2$nodes[[3]][c("kind", "inputs", "on", "how")]
zt_plan <- function(x, schema) {
  call <- sys.call()
  if (!is.function(x) || is.primitive(x)) {
    zutable_abort("type", paste(
      "zt_plan() takes a query, a function of its input tables, as in",
      "zt_plan(function(x) x[a > 1], schema(a = int32))"
    ), call = call)
  }
  args <- names(formals(x))
  if (!length(args) || "..." %in% args) {
    zutable_abort("syntax", paste(
      "the query passed to zt_plan() takes each input table as a named",
      "argument, as in function(x, y), and not `...`"
    ), call = call)
  }
  if (missing(schema)) {
    zutable_abort("syntax", paste(
      "zt_plan() needs the schema of each input: zt_plan(query, schema(...)), or",
      "a list of schemas named by the query's arguments"
    ), call = call)
  }
  schemas <- zt_plan_schemas(schema, args, call)
  inputs <- lapply(schemas, function(s) {
    new_zutable(lapply(s$fields, function(f) zt_empty(f$type, 0L)), s, 0L)
  })
  zt_plan_trace(x, inputs, execute = FALSE, call)
}

# The schema of each argument of the query, in the arguments' order.
zt_plan_schemas <- function(schema, args, call) {
  if (inherits(schema, "zutable_schema")) {
    if (length(args) != 1L) {
      zutable_abort("syntax", sprintf(paste(
        "the query has %d inputs; give `schema` as a list of schemas",
        "named by its arguments, as in list(%s = schema(...))"
      ), length(args), args[[1L]]), call = call)
    }
    out <- list(schema)
    names(out) <- args
    return(out)
  }
  if (!is.list(schema) || is.object(schema) ||
      !all(vapply(schema, inherits, NA, what = "zutable_schema"))) {
    zutable_abort("type", paste(
      "`schema` is a schema from schema(), or a list of them named by the",
      "query's arguments"
    ), call = call)
  }
  nms <- names(schema)
  if (is.null(nms) || anyDuplicated(nms) || !setequal(nms, args) ||
      length(nms) != length(args)) {
    zutable_abort("syntax", sprintf(paste(
      "`schema` names each argument of the query once: %s"
    ), paste(args, collapse = ", ")), call = call)
  }
  schema[args]
}

# Call the query `f` on `tables` (named by its arguments), each tagged as an
# input, and copy the record of its result. `execute = FALSE` skips each
# bracket's execution, which zt_plan() asks for; the tests run it on data
# with `execute = TRUE`, the differential oracle of the shape.
zt_plan_trace <- function(f, tables, execute, call) {
  for (nm in names(tables)) {
    s <- attr(tables[[nm]], "schema", exact = TRUE)
    attr(tables[[nm]], "plan") <- list(
      source = list(kind = "input", name = nm, schema = s),
      steps = list(), schema = s
    )
  }
  old <- zt_state$planning
  zt_state$planning <- list(execute = execute)
  on.exit(zt_state$planning <- old, add = TRUE)
  out <- do.call(f, unname(tables))
  zt_plan_export(out, call)
}

# Whether a bracket's execution is skipped (zt_plan() on schemas alone).
zt_planning_only <- function() {
  p <- zt_state$planning
  !is.null(p) && !isTRUE(p$execute)
}

# A bracket's result under zt_plan(): no rows, its schema and its record.
zt_planned_result <- function(plan) {
  s <- plan$schema
  out <- new_zutable(lapply(s$fields, function(f) zt_empty(f$type, 0L)), s, 0L)
  attr(out, "plan") <- zt_plan_record(plan)
  out
}

# join() under zt_plan(): the record of a join of x's record and y's.
zt_join_record <- function(out, x, y, keys, how, multiple, na_equal, suffix) {
  s <- attr(out, "schema", exact = TRUE)
  attr(out, "plan") <- list(
    source = list(kind = "join", schema = s,
                  x = attr(x, "plan", exact = TRUE),
                  y = attr(y, "plan", exact = TRUE),
                  on = list(x = keys$x, y = keys$y), how = how,
                  multiple = multiple, na_equal = na_equal, suffix = suffix),
    steps = list(), schema = s
  )
  out
}

# --- the documented shape, version 1 ----------------------------------------

zt_plan_version <- 1L

zt_plan_export <- function(out, call) {
  refuse <- function(why) {
    zutable_abort("syntax", paste(
      "zt_plan() takes a query made of brackets and join() over its inputs;",
      why
    ), call = call)
  }
  if (!is_zutable(out)) {
    refuse(sprintf("this one returned %s, not a table",
                   paste0("<", class(out)[[1L]], ">")))
  }
  rec <- attr(out, "plan", exact = TRUE)
  if (is.null(rec) || !identical(rec$schema, attr(out, "schema", exact = TRUE))) {
    refuse(paste(
      "its result was made outside them, by a value form such as x[1:2, ],",
      "a block, or a base function"
    ))
  }
  acc <- new.env(parent = emptyenv())
  acc$nodes <- list()
  acc$inputs <- list()
  zt_export_record(rec, acc, refuse)
  list(version = zt_plan_version, nodes = acc$nodes)
}

zt_export_add <- function(acc, node) {
  id <- length(acc$nodes) + 1L
  acc$nodes[[id]] <- c(list(id = id), node)
  id
}

# Copy one record and its sources into `acc`; the id of its result.
zt_export_record <- function(rec, acc, refuse) {
  if (length(rec$unknown)) {
    refuse(sprintf("column `%s` was written outside them, by a replacement",
                   rec$unknown[[1L]]))
  }
  src <- rec$source
  cur <- switch(src$kind %||% "",
    input = {
      id <- acc$inputs[[src$name]]
      if (is.null(id)) {
        id <- zt_export_add(acc, list(kind = "input", inputs = integer(),
                                      schema = zt_export_schema(src$schema),
                                      name = src$name))
        acc$inputs[[src$name]] <- id
      }
      id
    },
    join = {
      if (is.null(src$x) || is.null(src$y)) {
        refuse("it joins a table that is not one of its inputs")
      }
      ix <- zt_export_record(src$x, acc, refuse)
      iy <- zt_export_record(src$y, acc, refuse)
      zt_export_add(acc, list(
        kind = "join", inputs = c(ix, iy), schema = zt_export_schema(src$schema),
        on = src$on, how = src$how, multiple = src$multiple,
        na_equal = src$na_equal, suffix = src$suffix
      ))
    },
    table = {
      if (is.null(src$parent)) {
        refuse(paste(
          "it reads a table that is not one of its inputs, or one made",
          "outside them, by a value form such as x[1:2, ], a block, or a",
          "base function"
        ))
      }
      zt_export_record(src$parent, acc, refuse)
    },
    refuse("its record is not one zt_plan() knows")
  )
  # A column a project leaves out can still be a sort key of its bracket:
  # it is read from the project's input.
  project_input <- NA_integer_
  for (st in rec$steps) {
    input_schema <- acc$nodes[[cur]]$schema
    from_input <- function(name) cur
    schema <- zt_export_schema(st$schema)
    node <- switch(st$op,
      filter = list(kind = "filter", predicate = zt_export_expr(st$predicate, from_input)),
      project = {
        project_input <- cur
        list(kind = "project", exprs = lapply(st$exprs, zt_export_expr, ref = from_input))
      },
      aggregate = {
        self <- length(acc$nodes) + 1L
        out_names <- names(st$schema)
        # In having, a name outside an aggregate is the result's; an
        # aggregate's arguments read the input (D52, #123).
        from_result <- function(name) if (name %in% out_names) self else cur
        list(kind = "aggregate",
             by = lapply(st$by, zt_export_expr, ref = from_input),
             aggregates = lapply(st$exprs, zt_export_expr, ref = from_input),
             having = if (!is.null(st$having)) {
               zt_export_expr(st$having, from_result, agg_ref = from_input)
             })
      },
      distinct = list(kind = "distinct"),
      sort = {
        from_sort <- function(name) {
          if (name %in% names(input_schema) || is.na(project_input)) cur else project_input
        }
        list(kind = "sort", keys = lapply(st$keys, function(k) {
          list(expr = zt_export_expr(k$node, from_sort), desc = isTRUE(k$desc))
        }))
      },
      limit = list(kind = "limit", n = st$n),
      update = refuse("it updates a table with `:=`"),
      refuse(sprintf("its step `%s` is not one zt_plan() knows", st$op))
    )
    head <- list(kind = node$kind, inputs = cur, schema = schema)
    cur <- zt_export_add(acc, c(head, node[-1L]))
  }
  cur
}

# An expression; `ref(name)` gives the id of the node a column is read from.
# `agg_ref`, when given, resolves the names inside an aggregate's arguments.
zt_export_expr <- function(node, ref, agg_ref = NULL) {
  if (!is.null(agg_ref) && identical(node$kind, "call") &&
      identical(zt_vocab[[node$fn]]$kind, "aggregate")) {
    ref <- agg_ref
    agg_ref <- NULL
  }
  body <- switch(node$kind,
    col = list(kind = "column", name = node$name, input = ref(node$name)),
    lit = list(kind = "literal", value = node$value),
    call = c(
      list(kind = "call", fn = node$fn,
           args = lapply(unname(node$args), zt_export_expr, ref = ref, agg_ref = agg_ref)),
      if (identical(node$fn, "case")) list(conditions = node$n_conds)
    ),
    window = list(kind = "window", aggregate = zt_export_expr(node$agg, ref),
                  by = lapply(unname(node$by), zt_export_expr, ref = ref)),
    r = list(kind = "r", expr = node$expr, columns = as.character(node$columns)),
    stop(sprintf("zt_export_expr: no export for a `%s` node", node$kind))
  )
  c(body, list(type = zt_export_type(node$type), nullable = isTRUE(node$nullable)))
}

zt_export_schema <- function(s) zt_export_fields(s$fields)

zt_export_fields <- function(fields) {
  out <- lapply(fields, function(f) {
    list(name = f$name, type = zt_export_type(f$type), nullable = isTRUE(f$nullable))
  })
  names(out) <- vapply(fields, function(f) f$name, "")
  out
}

# A type as a plain list, its parameters named as ?zt_plan documents them.
zt_export_type <- function(t) {
  if (is.null(t)) return(NULL)
  switch(t$id,
    timestamp = list(id = "timestamp", unit = t$unit, tz = t$tz),
    decimal = list(id = "decimal", precision = t$precision, scale = t$scale),
    enum = list(id = "enum", levels = t$levels),
    list = list(id = "list", value = zt_export_type(t$value)),
    struct = list(id = "struct", fields = zt_export_fields(t$fields)),
    r_class = list(id = "r_class", class = t$class),
    extension = list(id = "extension", name = t$name,
                     storage = zt_export_type(t$storage)),
    list(id = t$id)
  )
}
