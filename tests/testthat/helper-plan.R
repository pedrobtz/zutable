# Helpers of test-plan.R, kept here so that test_check(shuffle = TRUE)
# defines them before any test runs.

# The R vector each logical type is held in, by base R's predicates: an
# oracle apart from vector_problem() (#72).
base_type_is <- function(v, id) {
  plain_class <- is.null(oldClass(v))
  switch(id,
    int32 = is.integer(v) && plain_class,
    float64 = is.double(v) && plain_class,
    bool = is.logical(v) && plain_class,
    string = is.character(v) && plain_class,
    date = is.double(v) && identical(oldClass(v), "Date"),
    stop("no base reading for ", id)
  )
}

# --- zt_plan() (D65) -------------------------------------------------------------

# A schema() in the shape ?zt_plan documents, built from the package's own
# objects apart from zt_export_schema(): name, type and nullability, the
# type's parameters as the type object holds them.
plain_type <- function(t) {
  out <- unclass(t)
  if (identical(out$id, "list")) out$value <- plain_type(out$value)
  if (identical(out$id, "struct")) out$fields <- plain_fields(out$fields)
  if (identical(out$id, "extension")) out$storage <- plain_type(out$storage)
  out
}

plain_fields <- function(fields) {
  lapply(fields, function(f) {
    list(name = f$name, type = plain_type(f$type), nullable = f$nullable)
  })
}

plain_schema <- function(s) plain_fields(s$fields)

# The record of a result run on data, its root source (an anonymous table)
# read as the input `name`, so that it can be copied as zt_plan() copies one.
record_from_input <- function(rec, name) {
  if (is.null(rec$source$parent)) {
    rec$source <- list(kind = "input", name = name, schema = rec$source$schema)
  } else {
    rec$source$parent <- record_from_input(rec$source$parent, name)
  }
  rec
}

# Every expression of a plan, with the node holding it.
plan_exprs_of <- function(p) {
  out <- list()
  walk <- function(e, node) {
    out[[length(out) + 1L]] <<- list(expr = e, node = node)
    for (a in c(e$args, e$by, if (!is.null(e$aggregate)) list(e$aggregate))) {
      walk(a, node)
    }
  }
  for (n in p$nodes) {
    tops <- c(list(n$predicate, n$having), n$exprs, n$by, n$aggregates,
              lapply(n$keys, function(k) k$expr))
    for (e in Filter(Negate(is.null), tops)) walk(e, n)
  }
  out
}

# The shape ?zt_plan documents, checked on a plan: each node's id is its
# position, it reads only nodes before it, and every expression has a type
# and nullability. Every column reference names a node that has the column
# with that type: the node's input, or, for `having`, the aggregate itself,
# or, for a sort key, the input of a project before it.
expect_plan_shape <- function(p, info = NULL) {
  expect_identical(names(p), c("version", "nodes"), info = info)
  expect_identical(p$version, 1L, info = info)
  kinds <- c("input", "filter", "project", "aggregate", "distinct", "sort",
             "limit", "join")
  for (k in seq_along(p$nodes)) {
    n <- p$nodes[[k]]
    expect_identical(names(n)[1:4], c("id", "kind", "inputs", "schema"), info = info)
    expect_identical(n$id, k, info = info)
    expect_true(n$kind %in% kinds, info = info)
    expect_true(all(n$inputs < k), info = info)
    expect_identical(length(n$inputs),
                     switch(n$kind, input = 0L, join = 2L, 1L), info = info)
  }
  for (x in plan_exprs_of(p)) {
    e <- x$expr
    expect_true(e$kind %in% c("column", "literal", "call", "window", "r"), info = info)
    expect_true(is.list(e$type) && is.character(e$type$id), info = info)
    expect_true(is.logical(e$nullable) && length(e$nullable) == 1L, info = info)
    if (identical(e$kind, "column")) {
      from <- p$nodes[[e$input]]
      f <- from$schema[[e$name]]
      expect_false(is.null(f), info = paste(info, e$name))
      expect_identical(e$type, f$type, info = paste(info, e$name))
      expect_identical(e$nullable, f$nullable, info = paste(info, e$name))
      ok <- e$input %in% x$node$inputs ||
        (identical(x$node$kind, "aggregate") && e$input == x$node$id) ||
        (identical(x$node$kind, "sort") &&
           identical(p$nodes[[x$node$inputs]]$kind, "project") &&
           e$input == p$nodes[[x$node$inputs]]$inputs)
      expect_true(ok, info = paste(info, e$name))
    }
  }
}

# The inputs and queries of test-plan-accessor.R.
plan_inputs <- function() {
  pos_s <- schema(id = not_null(int32), desk = string, px = float64,
                  qty = int32, day = date)
  pos <- as_zutable(data.frame(
    id = 1:6, desk = c("a", "b", "a", NA, "b", "a"),
    px = c(1.5, NA, 3, 4, -1, 2), qty = c(10L, 20L, NA, 5L, 7L, 1L),
    day = as.Date("2026-01-01") + c(0, 1, 1, 2, 3, 5)
  ), pos_s)
  ord_s <- schema(id = not_null(int32), cust = int32, amt = float64)
  ord <- as_zutable(data.frame(id = 1:5, cust = c(10L, 20L, 10L, NA, 30L),
                               amt = c(5, 1, 2, 8, NA)), ord_s)
  ppl_s <- schema(cust_id = int32, name = string, amt = float64)
  ppl <- as_zutable(data.frame(cust_id = c(10L, 20L, 40L, NA),
                               name = c("Ada", "Linus", "Grace", "Nobody"),
                               amt = c(1, 2, 3, 4)), ppl_s)
  list(schemas = list(pos = pos_s, ord = ord_s, ppl = ppl_s),
       tables = list(pos = pos, ord = ord, ppl = ppl))
}

# Queries over the inputs above. `args` names the inputs each argument is,
# and `steps` gives, for each node after the inputs in plan order, the
# query whose result is that node's: its schema() is the node's oracle.
plan_queries <- function() {
  chain <- function(...) {
    fs <- list(...)
    steps <- Reduce(function(f, g) function(x) g(f(x)), fs, accumulate = TRUE)
    list(f = steps[[length(steps)]], args = c(x = "pos"), steps = steps)
  }
  on_join <- function(o, p) {
    join(o, p, on = .(cust == cust_id), how = "left", suffix = c(".o", ".p"))
  }
  list(
    chain = chain(
      function(x) x[px > 1],
      function(x) x[, .(id, desk, notional = px * qty, later = day + 1L)],
      function(x) x[order = .(desc(notional), id)],
      function(x) x[limit = 3]
    ),
    aggregate = chain(
      function(x) x[!is.na(desk)],
      function(x) x[, .(n = count(), total = sum(px), avg = mean(qty)),
                    by = desk, having = n > 1 & max(qty) > 5]
    ),
    summary = chain(function(x) x[, .(n = .N, first_day = min(day))]),
    distinct = chain(
      function(x) x[, .(desk, big = px > 2)],
      function(x) x[distinct = TRUE]
    ),
    expressions = chain(function(x) x[, .(
      .all, s = over(sum(px), by = desk), band = case(px > 2 ~ "hi", .default = "lo"),
      q = cast(qty, float64), inset = desk %in% c("a", "b"),
      twice = r(px * 2, float64), up = upper(coalesce(desk, "z"))
    )]),
    # One bracket of several clauses, and a sort key the project leaves out.
    clauses = list(
      f = function(x) x[px > 0, .(id, v = px), order = qty, limit = 2],
      args = c(x = "pos"),
      steps = list(
        function(x) x[px > 0],
        function(x) x[px > 0, .(id, v = px)],
        function(x) x[px > 0, .(id, v = px), order = qty],
        function(x) x[px > 0, .(id, v = px), order = qty, limit = 2]
      )
    ),
    join = list(
      f = function(o, p) on_join(o, p)[amt.o > 1, .(id, name, amt.o)],
      args = c(o = "ord", p = "ppl"),
      steps = list(
        on_join,
        function(o, p) on_join(o, p)[amt.o > 1],
        function(o, p) on_join(o, p)[amt.o > 1, .(id, name, amt.o)]
      )
    ),
    # Nodes in plan order: input o, its filter, input p, the join.
    join_sides = list(
      f = function(o, p) join(o[amt > 1], p, on = .(cust == cust_id), how = "full",
                              suffix = c(".o", ".p")),
      args = c(o = "ord", p = "ppl"),
      steps = list(
        function(o, p) o[amt > 1],
        function(o, p) join(o[amt > 1], p, on = .(cust == cust_id), how = "full",
                            suffix = c(".o", ".p"))
      )
    ),
    semi = list(
      f = function(o, p) join(o, p, on = .(cust == cust_id), how = "semi"),
      args = c(o = "ord", p = "ppl"),
      steps = list(function(o, p) join(o, p, on = .(cust == cust_id), how = "semi"))
    )
  )
}

plan_of <- function(q, inp) {
  schemas <- inp$schemas[q$args]
  names(schemas) <- names(q$args)
  zt_plan(q$f, schemas)
}

run_on <- function(f, q, inp) do.call(f, unname(inp$tables[q$args]))
