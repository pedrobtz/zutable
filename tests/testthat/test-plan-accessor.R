# zt_plan() (design D65): the typed plan of a query, from its input schemas
# alone, in the documented and versioned shape of ?zt_plan. The oracles are
# the same query run on data (its plan, and schema() of every step's
# result) and the invariants ?zt_plan states.

test_that("the plan from schemas alone is the plan of the query run on data", {
  inp <- plan_inputs()
  for (nm in names(plan_queries())) {
    q <- plan_queries()[[nm]]
    p <- plan_of(q, inp)
    # The same trace over tables with rows, every bracket executed.
    tables <- inp$tables[q$args]
    names(tables) <- names(q$args)
    expect_identical(p, zt_plan_trace(q$f, tables, execute = TRUE, NULL), info = nm)
    # And the record the bracket keeps outside zt_plan() (D51), for a query of
    # one input: no join records itself there.
    if (length(q$args) == 1L) {
      res <- run_on(q$f, q, inp)
      attr(res, "plan") <- record_from_input(attr(res, "plan"), names(q$args))
      expect_identical(p, zt_plan_export(res, NULL), info = nm)
    }
  }
})

test_that("each node's schema is schema() of the step run on data", {
  inp <- plan_inputs()
  for (nm in names(plan_queries())) {
    q <- plan_queries()[[nm]]
    p <- plan_of(q, inp)
    steps <- Filter(function(n) n$kind != "input", p$nodes)
    expect_identical(length(steps), length(q$steps), info = nm)
    for (k in seq_along(steps)) {
      want <- plain_schema(schema(run_on(q$steps[[k]], q, inp)))
      expect_identical(steps[[k]]$schema, want, info = paste(nm, steps[[k]]$kind))
    }
    for (n in Filter(function(n) n$kind == "input", p$nodes)) {
      expect_identical(n$schema, plain_schema(inp$schemas[[q$args[[n$name]]]]), info = nm)
    }
  }
})

test_that("plans have the documented shape and resolve every column", {
  inp <- plan_inputs()
  for (nm in names(plan_queries())) {
    expect_plan_shape(plan_of(plan_queries()[[nm]], inp), info = nm)
  }
})

test_that("every documented node and expression kind is reached", {
  inp <- plan_inputs()
  plans <- lapply(plan_queries(), plan_of, inp = inp)
  kinds <- unique(unlist(lapply(plans, function(p) vapply(p$nodes, function(n) n$kind, ""))))
  expect_setequal(kinds, c("input", "filter", "project", "aggregate", "distinct",
                           "sort", "limit", "join"))
  ekinds <- unique(unlist(lapply(plans, function(p) {
    vapply(plan_exprs_of(p), function(x) x$expr$kind, "")
  })))
  expect_setequal(ekinds, c("column", "literal", "call", "window", "r"))
})

test_that("expressions carry their vocabulary names, types and nullability", {
  inp <- plan_inputs()
  q <- function(x) {
    x[, .(a = px * qty, b = (px * qty) + 1, c = is.na(desk), d = coalesce(desk, "z"),
          e = cast(qty, string), f = case(qty > 5L ~ id, .default = 0L))]
  }
  p <- zt_plan(q, inp$schemas$pos)
  ex <- p$nodes[[2]]$exprs
  s <- p$nodes[[2]]$schema
  want <- plain_schema(schema(q(inp$tables$pos)))
  # A nested call has the type and nullability of the same call selected
  # alone, run on data; each top-level one those of its result column.
  expect_identical(ex$b$args[[1]][c("type", "nullable")], want$a[c("type", "nullable")])
  for (n in names(ex)) {
    expect_identical(ex[[n]]$type, want[[n]]$type, info = n)
    expect_identical(ex[[n]]$nullable, want[[n]]$nullable, info = n)
  }
  expect_identical(ex$a$fn, "*")
  expect_identical(vapply(ex$a$args, function(a) a$name, ""), c("px", "qty"))
  expect_identical(ex$b$args[[2]]$kind, "literal")
  expect_identical(ex$b$args[[2]]$value, 1)
  expect_identical(ex$c$fn, "is.na")
  expect_identical(ex$d$fn, "coalesce")
  expect_identical(ex$e$fn, "cast")
  expect_identical(ex$e$type, list(id = "string"))
  expect_identical(ex$f$fn, "case")
  expect_identical(ex$f$conditions, 1L)
  expect_identical(vapply(ex$f$args, function(a) a$kind, ""), c("call", "column", "literal"))
  # Synonyms are recorded by their entry's name (D20): toupper() is upper().
  p2 <- zt_plan(function(x) x[, .(u = toupper(desk), n = .N), by = desk], inp$schemas$pos)
  expect_identical(p2$nodes[[2]]$aggregates$u$fn, "upper")
  expect_identical(p2$nodes[[2]]$aggregates$n$fn, "count")
})

test_that("a sort key a project left out is read from the project's input", {
  inp <- plan_inputs()
  q <- function(x) x[px > 0, .(id, v = px), order = qty]
  p <- zt_plan(q, inp$schemas$pos)
  expect_identical(vapply(p$nodes, function(n) n$kind, ""),
                   c("input", "filter", "project", "sort"))
  key <- p$nodes[[4]]$keys[[1]]$expr
  expect_identical(key[c("kind", "name", "input")],
                   list(kind = "column", name = "qty", input = 2L))
  # The order the plan states is the one the query gives on data.
  d <- inp$tables$pos[px > 0]
  expect_identical(q(inp$tables$pos)$id, d$id[order(d$qty, na.last = TRUE)])
})

test_that("having reads the aggregate's result and its input", {
  inp <- plan_inputs()
  p <- zt_plan(function(x) x[, .(n = count()), by = desk, having = n > 1 & max(qty) > 5],
            inp$schemas$pos)
  h <- p$nodes[[2]]$having
  n_ref <- h$args[[1]]$args[[1]]
  qty_ref <- h$args[[2]]$args[[1]]$args[[1]]
  expect_identical(n_ref[c("name", "input")], list(name = "n", input = 2L))
  expect_identical(qty_ref[c("name", "input")], list(name = "qty", input = 1L))
  expect_null(zt_plan(function(x) x[, .(n = count()), by = desk], inp$schemas$pos)$nodes[[2]]$having)
  expect_true("having" %in% names(zt_plan(function(x) x[, .(n = count()), by = desk],
                                       inp$schemas$pos)$nodes[[2]]))
})

test_that("in having, a name inside an aggregate reads the input, outside the result (#123)", {
  inp <- plan_inputs()
  p <- zt_plan(function(x) x[, .(qty = sum(qty)), by = desk,
                            having = qty > 1 & max(qty) > 5 & count(desk) > 1L],
               inp$schemas$pos)
  h <- p$nodes[[2]]$having
  bare <- h$args[[1]]$args[[1]]$args[[1]]
  inside <- h$args[[1]]$args[[2]]$args[[1]]$args[[1]]
  key <- h$args[[2]]$args[[1]]$args[[1]]
  expect_identical(bare[c("name", "input")], list(name = "qty", input = 2L))
  expect_identical(bare$type$id, "float64")
  expect_identical(inside[c("name", "input")], list(name = "qty", input = 1L))
  expect_identical(inside$type$id, "int32")
  expect_identical(key[c("name", "input")], list(name = "desk", input = 1L))
})

test_that("a join node records join()'s arguments, and an input read twice is one node", {
  inp <- plan_inputs()
  p <- zt_plan(function(x) join(x, x[px > 2], on = id, suffix = c("", ".r"), how = "left",
                             multiple = "first", na_equal = FALSE),
            inp$schemas$pos)
  expect_identical(vapply(p$nodes, function(n) n$kind, ""), c("input", "filter", "join"))
  j <- p$nodes[[3]]
  expect_identical(j$inputs, c(1L, 2L))
  expect_identical(j[c("on", "how", "multiple", "na_equal", "suffix")],
                   list(on = list(x = "id", y = "id"), how = "left", multiple = "first",
                        na_equal = FALSE, suffix = c("", ".r")))
  p2 <- zt_plan(function(o, p) join(o, p, on = .(cust == cust_id), suffix = c("", ".p")),
             list(p = inp$schemas$ppl, o = inp$schemas$ord))
  expect_identical(p2$nodes[[3]]$on, list(x = "cust", y = "cust_id"))
  expect_identical(vapply(p2$nodes[1:2], function(n) n$name, ""), c("o", "p"))
})

test_that("types are plain lists with their parameters", {
  s <- schema(t = timestamp("ms", "Europe/Lisbon"), u = timestamp("s", NULL),
              e = enum(c("lo", "hi")), l = list(int32),
              st = struct(a = not_null(int32), b = string), k = not_null(bool))
  p <- zt_plan(function(x) x[, .(.all)], s)
  expect_identical(p$nodes[[2]]$schema, plain_schema(s))
  expect_identical(p$nodes[[2]]$schema$t$type,
                   list(id = "timestamp", unit = "ms", tz = "Europe/Lisbon"))
  expect_identical(p$nodes[[2]]$schema$u$type, list(id = "timestamp", unit = "s", tz = NULL))
  expect_identical(p$nodes[[2]]$schema$e$type, list(id = "enum", levels = c("lo", "hi")))
  expect_identical(p$nodes[[2]]$schema$st$type$fields$a,
                   list(name = "a", type = list(id = "int32"), nullable = FALSE))
  expect_false(p$nodes[[2]]$schema$k$nullable)
  expect_false(inherits(p$nodes[[2]]$schema$t$type, "zutable_type"))
})

test_that("zt_plan() reads no data and runs no r() expression", {
  inp <- plan_inputs()
  p <- zt_plan(function(x) x[, .(id, z = r(stop("zt_plan() ran r()"), float64))],
            inp$schemas$pos)
  expect_identical(p$nodes[[2]]$exprs$z$kind, "r")
  expect_identical(p$nodes[[2]]$exprs$z$expr, quote(stop("zt_plan() ran r()")))
  expect_identical(p$nodes[[2]]$exprs$z$type, list(id = "float64"))
  seen <- NULL
  zt_plan(function(x) {
    seen <<- nrow(x)
    x[px > 1]
  }, inp$schemas$pos)
  expect_identical(seen, 0L)
})

test_that("zt_plan() leaves nothing behind", {
  inp <- plan_inputs()
  expect_error(zt_plan(function(o, p) {
    join(o, p, on = .(cust == cust_id), suffix = c("", ".p"))
    stop("mid-query")
  }, list(o = inp$schemas$ord, p = inp$schemas$ppl)), "mid-query")
  j <- join(inp$tables$ord, inp$tables$ppl, on = .(cust == cust_id), suffix = c("", ".p"))
  expect_null(attr(j, "plan", exact = TRUE))
  expect_identical(nrow(inp$tables$pos[px > 1]), 4L)
  expect_null(attr(inp$tables$pos, "plan", exact = TRUE))
})

test_that("zt_plan() refuses what is not a query, with its class", {
  inp <- plan_inputs()
  s <- inp$schemas$pos
  # Not a function.
  expect_error(zt_plan(inp$tables$pos, s), class = "zutable_type_error")
  expect_error(zt_plan("x[px > 1]", s), class = "zutable_type_error")
  expect_error(zt_plan(NULL, s), class = "zutable_type_error")
  expect_error(zt_plan(sum, s), class = "zutable_type_error")
  # Not a function of named inputs, or schemas that do not name them.
  expect_error(zt_plan(function() 1, s), class = "zutable_syntax_error")
  expect_error(zt_plan(function(...) 1, s), class = "zutable_syntax_error")
  expect_error(zt_plan(function(x) x), class = "zutable_syntax_error")
  expect_error(zt_plan(function(x) x, data.frame(a = 1)), class = "zutable_type_error")
  expect_error(zt_plan(function(x) x, list(x = 1)), class = "zutable_type_error")
  expect_error(zt_plan(function(x) x, list(y = s)), class = "zutable_syntax_error")
  expect_error(zt_plan(function(x) x, list(s)), class = "zutable_syntax_error")
  expect_error(zt_plan(function(x) x, list(x = s, x = s)), class = "zutable_syntax_error")
  expect_error(zt_plan(function(o, p) join(o, p, on = id), s), class = "zutable_syntax_error")
  expect_error(zt_plan(function(o, p) join(o, p, on = id), list(o = s)),
               class = "zutable_syntax_error")
})

test_that("a schema that does not fit the query is refused as the bracket refuses it", {
  inp <- plan_inputs()
  s <- inp$schemas$pos
  cases <- list(
    list(f = function(x) x[, .(n = count()), by = .(b = book)], class = "zutable_schema_error"),
    list(f = function(x) x[, .(v = .col("book"))], class = "zutable_schema_error"),
    list(f = function(x) x[px > book], class = "zutable_syntax_error"),
    list(f = function(x) x[desk > 1], class = "zutable_type_error"),
    list(f = function(x) x[, .(v = sum(desk))], class = "zutable_type_error"),
    list(f = function(x) join(x, x, on = .(id == book)), class = "zutable_schema_error")
  )
  for (cs in cases) {
    # The oracle: the same query on a table of the schema.
    expect_error(cs$f(inp$tables$pos), class = cs$class)
    expect_error(zt_plan(cs$f, s), class = cs$class)
  }
})

test_that("zt_plan() refuses a query made outside the bracket and join()", {
  inp <- plan_inputs()
  s <- inp$schemas$pos
  other <- zutable(id = 1L)
  outside <- list(
    column = function(x) x$px,
    frame = function(x) as.data.frame(x),
    head = function(x) head(x),
    rows = function(x) x[1:2, ],
    columns = function(x) x[, c("id", "px")],
    value_then_query = function(x) x[, c("id", "px")][px > 1],
    rbind = function(x) rbind(x, x),
    update = function(x) {
      x[, px := 1]
      x[px > 0]
    },
    update_returned = function(x) x[, px := 1],
    replacement = function(x) {
      x$px <- 1
      x[px > 0]
    },
    block = function(x) x[, { v <- px * 2; .(v) }],
    other_table = function(x) join(x, other, on = id),
    other_left = function(x) join(other, x, on = id)
  )
  for (nm in names(outside)) {
    expect_error(zt_plan(outside[[nm]], s), class = "zutable_syntax_error", info = nm)
  }
  # Returning an input unchanged is the plan of one node.
  expect_identical(vapply(zt_plan(function(x) x, s)$nodes, function(n) n$kind, ""), "input")
})

test_that("the plan's version is 1", {
  p <- zt_plan(function(x) x, schema(a = int32))
  expect_identical(p$version, 1L)
  expect_identical(names(p), c("version", "nodes"))
})
