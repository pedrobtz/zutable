# The DuckDB oracle (design §7): a golden plan run through zutable's SQL
# emitter on DuckDB, compared with the rows the Lean model computed.
#
# zutable exports no entry point to its emitter yet (its design §11.4, After
# 0.1.0), so these helpers call its internal zt_sql_expr() through
# getFromNamespace(), by the maintainer's choice of 2026-12-10, until it
# does; a zutable refactor can break them, and then the DuckDB tests skip
# naming the function. Only the tests use it, never R/.
#
# zt_sql_expr() spells one typed expression of a plan. zt_plan()'s plan
# gives the nodes; duck_plan_sql() turns each expression back into the node
# the emitter takes (duck_node()) and puts the emitted expressions into one
# SELECT per node, having's in a column of the aggregate's SELECT that a
# WHERE then tests. Each SELECT keeps its rows' position in ".zt_row",
# which zutable's first() and last() order by and which gives the result
# zutable's row order (D22): input order, groups in order of first
# appearance, a sort's order with ties in their order, a join's rows in x's
# order (y's for a right join). Until Stage 6 the helper read the plan
# record (zutable's "plan" attribute, D51), which a join does not keep.

# zutable's internal emitter, or a skip naming it when zutable has none.
duck_emitter <- function(name = "zt_sql_expr", ns = "zutable") {
  emit <- tryCatch(
    utils::getFromNamespace(name, ns),
    error = function(e) NULL
  )
  if (!is.function(emit)) {
    testthat::skip(sprintf(
      paste(
        "%s has no internal %s() any more; the DuckDB comparison calls it",
        "until zutable exports an emitter (design §7)"
      ),
      ns,
      name
    ))
  }
  emit
}

skip_if_no_duckdb <- function() {
  testthat::skip_if_not_installed("duckdb")
  testthat::skip_if_not_installed("DBI")
}

# What skip_if_no_duckdb() does in a child R where `hide` cannot be loaded
# (NULL: hides nothing): "skipped" or "ran".
duckdb_skip_child <- function(hide = NULL) {
  lib <- withr::local_tempdir()
  for (pkg in hide) {
    dir.create(file.path(lib, pkg))
    writeLines(
      c(paste("Package:", pkg), "Version: 0.0.1"),
      file.path(lib, pkg, "DESCRIPTION")
    )
  }
  code <- withr::local_tempfile(fileext = ".R")
  writeLines(
    c(
      paste(
        "skip_if_no_duckdb <-",
        paste(deparse(skip_if_no_duckdb), collapse = "\n")
      ),
      "out <- tryCatch(",
      "  {skip_if_no_duckdb(); \"ran\"},",
      "  skip = function(cnd) \"skipped\"",
      ")",
      "cat(out, \"\\n\", sep = \"\")"
    ),
    code
  )
  withr::local_envvar(
    R_LIBS = paste(c(lib, .libPaths()), collapse = .Platform$path.sep),
    R_LIBS_USER = "",
    R_PROFILE_USER = "",
    R_ENVIRON_USER = ""
  )
  out <- suppressWarnings(system2(
    file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(code)),
    stdout = TRUE,
    stderr = TRUE
  ))
  utils::tail(out, 1L)
}

# An in-memory DuckDB connection, closed when `env` ends. Where duckdb
# can, it keeps its extension and secret store in a temporary directory,
# not in the user's home. proof_, because zutable's helper-vocabulary.R
# has a duck_connect() of its own, without `env`, which loads after this
# file and would replace it.
proof_duck_connect <- function(env = parent.frame()) {
  drv <- if ("shared_home" %in% names(formals(duckdb::duckdb))) {
    duckdb::duckdb(shared_home = FALSE)
  } else {
    duckdb::duckdb()
  }
  con <- DBI::dbConnect(drv)
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE), envir = env)
  con
}

duck_ident <- function(x) paste0('"', gsub('"', '""', x, fixed = TRUE), '"')

# The name a select carries a column of its input under, for a later sort
# that reads it (zutable §5.3: a sort key may read a column the select
# leaves out).
duck_carried <- function(name) paste0(".zt_in.", name)

# A zt_plan() expression (plan version 1) as the node zutable's emitter
# takes: `col`, `lit` and `call` for `column`, `literal` and `call`,
# `n_conds` for a case()'s `conditions`. A column of node `carried` is
# read under duck_carried()'s name.
duck_node <- function(e, carried = NULL) {
  switch(
    e$kind,
    column = list(
      kind = "col",
      name = if (identical(as.integer(e$input), carried)) {
        duck_carried(e$name)
      } else {
        e$name
      },
      type = e$type
    ),
    literal = list(kind = "lit", value = e$value, type = e$type),
    call = list(
      kind = "call",
      fn = e$fn,
      args = lapply(e$args, duck_node, carried = carried),
      type = e$type,
      n_conds = e$conditions
    ),
    stop("duck_node() has no expression ", e$kind, call. = FALSE)
  )
}

# having's expression with each column it reads from the aggregate's own
# result (`input`, the aggregate's node: zutable D52 as amended by its
# zuproof#123) replaced by that column's expression, so it can be emitted in the
# step's SELECT.
duck_having <- function(e, node) {
  if (identical(e$kind, "column") && identical(as.integer(e$input), node$id)) {
    return(node$by[[e$name]] %||% node$aggregates[[e$name]])
  }
  if (identical(e$kind, "call")) {
    e$args <- lapply(e$args, duck_having, node = node)
  }
  e
}

# The columns of node `id` expression `e` reads.
duck_columns_read <- function(e, id) {
  if (identical(e$kind, "column")) {
    return(if (identical(as.integer(e$input), as.integer(id))) e$name)
  }
  unlist(lapply(e$args, duck_columns_read, id = id))
}

# The SQL of a zt_plan() plan's nodes, over tables registered under the
# names of its inputs: list(sql, checks). `checks` are queries of a count
# above 1 exactly where zutable raises a join's multiple error.
duck_plan_sql <- function(nodes, emit) {
  sqls <- character(length(nodes))
  checks <- character()
  # The columns of a project's input that a sort of the project reads.
  carry <- function(node) {
    cols <- character()
    for (n in nodes) {
      if (
        identical(n$kind, "sort") && identical(as.integer(n$inputs), node$id)
      ) {
        for (k in n$keys) {
          cols <- c(cols, duck_columns_read(k$expr, node$inputs))
        }
      }
    }
    unique(cols)
  }
  for (node in nodes) {
    cols <- paste(duck_ident(names(node$schema)), collapse = ", ")
    from <- if (length(node$inputs)) sqls[[node$inputs[[1L]]]]
    expr <- function(e, carried = NULL) emit(duck_node(e, carried))
    sqls[[node$id]] <- switch(
      node$kind,
      input = sprintf(
        'SELECT %s, ".zt_row" FROM %s',
        cols,
        duck_ident(node$name)
      ),
      filter = sprintf(
        'SELECT %s, ".zt_row" FROM (%s) AS q WHERE %s',
        cols,
        from,
        expr(node$predicate)
      ),
      project = {
        carried <- carry(node)
        sprintf(
          'SELECT %s, ".zt_row" FROM (%s) AS q',
          paste(
            c(
              vapply(
                names(node$exprs),
                function(n) paste(expr(node$exprs[[n]]), "AS", duck_ident(n)),
                ""
              ),
              if (length(carried)) {
                paste(
                  duck_ident(carried),
                  "AS",
                  duck_ident(duck_carried(carried))
                )
              }
            ),
            collapse = ", "
          ),
          from
        )
      },
      aggregate = duck_aggregate_sql(node, from, cols, expr),
      # The first row of each distinct row: GROUP BY makes NULL one value,
      # NaN one, and -0 and 0 one, as zutable's distinct does (D47).
      distinct = sprintf(
        'SELECT %s, min(".zt_row") AS ".zt_row" FROM (%s) AS q GROUP BY %s',
        cols,
        from,
        cols
      ),
      # Stable, ties in their order; NA last in either direction.
      sort = {
        input <- nodes[[node$inputs]]
        carried <- if (identical(input$kind, "project")) {
          as.integer(input$inputs)
        }
        keys <- vapply(
          node$keys,
          function(k) {
            paste(
              expr(k$expr, carried),
              if (isTRUE(k$desc)) "DESC" else "ASC",
              "NULLS LAST"
            )
          },
          ""
        )
        sprintf(
          'SELECT %s, row_number() OVER (ORDER BY %s) AS ".zt_row" FROM (%s) AS q',
          cols,
          paste(c(keys, '".zt_row"'), collapse = ", "),
          from
        )
      },
      limit = if (is.finite(node$n)) {
        sprintf(
          'SELECT %s, ".zt_row" FROM (%s) AS q ORDER BY ".zt_row" LIMIT %.0f',
          cols,
          from,
          node$n
        )
      } else {
        sprintf('SELECT %s, ".zt_row" FROM (%s) AS q', cols, from)
      },
      join = {
        j <- duck_join_sql(
          node,
          sqls[[node$inputs[[1L]]]],
          sqls[[node$inputs[[2L]]]],
          nodes[[node$inputs[[1L]]]],
          nodes[[node$inputs[[2L]]]]
        )
        checks <- c(checks, j$check)
        j$sql
      },
      stop("duck_plan_sql() has no node ", node$kind, call. = FALSE)
    )
  }
  last <- nodes[[length(nodes)]]
  list(
    sql = sprintf(
      'SELECT %s FROM (%s) AS q ORDER BY ".zt_row"',
      paste(duck_ident(names(last$schema)), collapse = ", "),
      sqls[[last$id]]
    ),
    checks = checks
  )
}

duck_aggregate_sql <- function(node, from, cols, expr) {
  out <- vapply(
    names(node$schema),
    function(n) {
      paste(
        expr(node$by[[n]] %||% node$aggregates[[n]]),
        "AS",
        duck_ident(n)
      )
    },
    ""
  )
  if (!is.null(node$having)) {
    out <- c(out, paste(expr(duck_having(node$having, node)), 'AS ".zt_keep"'))
  }
  sql <- if (length(node$by)) {
    sprintf(
      'SELECT %s, min(".zt_row") AS ".zt_row" FROM (%s) AS q GROUP BY %s',
      paste(out, collapse = ", "),
      from,
      paste(vapply(node$by, expr, ""), collapse = ", ")
    )
  } else {
    sprintf(
      'SELECT %s, 1 AS ".zt_row" FROM (%s) AS q',
      paste(out, collapse = ", "),
      from
    )
  }
  if (is.null(node$having)) {
    sql
  } else {
    sprintf(
      'SELECT %s, ".zt_row" FROM (%s) AS q WHERE ".zt_keep"',
      cols,
      sql
    )
  }
}

# join() (zutable §10, D54) of `xs` and `ys`, the SQL of its input nodes
# `xn` and `yn`. The pairs of rows whose keys match (IS NOT DISTINCT FROM
# under na_equal = TRUE, = under FALSE, so a NULL key matches nothing);
# those `multiple` picks for each row of x (of y for a right join); the
# rows of x (left, full) or of y (right) that no pair has; for a full join,
# the rows of y that no picked pair has, last. list(sql, check): `check`,
# under multiple = "error", the most pairs a row of x (of y) is in.
duck_join_sql <- function(node, xs, ys, xn, yn) {
  on <- node$on
  how <- node$how
  eq <- if (isTRUE(node$na_equal)) "IS NOT DISTINCT FROM" else "="
  cond <- paste(
    sprintf("lx.%s %s ry.%s", duck_ident(on$x), eq, duck_ident(on$y)),
    collapse = " AND "
  )
  x_cols <- names(xn$schema)
  if (how %in% c("semi", "anti")) {
    return(list(
      sql = sprintf(
        paste(
          'SELECT %s, lx.".zt_row" FROM (%s) AS lx',
          "WHERE %sEXISTS (SELECT 1 FROM (%s) AS ry WHERE %s)"
        ),
        paste0("lx.", duck_ident(x_cols), collapse = ", "),
        xs,
        if (identical(how, "anti")) "NOT " else "",
        ys,
        cond
      )
    ))
  }
  pairs <- sprintf(
    paste(
      'SELECT lx.".zt_row" AS xr, ry.".zt_row" AS yr',
      "FROM (%s) AS lx JOIN (%s) AS ry ON %s"
    ),
    xs,
    ys,
    cond
  )
  per <- if (identical(how, "right")) "yr" else "xr"
  other <- if (identical(how, "right")) "xr" else "yr"
  picked <- if (node$multiple %in% c("first", "last")) {
    sprintf(
      paste(
        "SELECT xr, yr FROM (SELECT xr, yr, row_number() OVER",
        "(PARTITION BY %s ORDER BY %s %s) AS rn FROM (%s) AS p) AS p",
        "WHERE rn = 1"
      ),
      per,
      other,
      if (identical(node$multiple, "first")) "ASC" else "DESC",
      pairs
    )
  } else {
    pairs
  }
  check <- if (identical(node$multiple, "error")) {
    sprintf(
      paste(
        "SELECT coalesce(max(n), 0) AS n FROM",
        "(SELECT count(*) AS n FROM (%s) AS p GROUP BY %s) AS c"
      ),
      pairs,
      per
    )
  }
  # The result's columns: x's, a key taking y's value in a row of y alone,
  # then y's other columns.
  x_expr <- paste0("lx.", duck_ident(x_cols))
  if (how %in% c("right", "full")) {
    ki <- match(x_cols, on$x)
    keyed <- !is.na(ki)
    x_expr[keyed] <- sprintf(
      'CASE WHEN lx.".zt_row" IS NULL THEN ry.%s ELSE lx.%s END',
      duck_ident(on$y[ki[keyed]]),
      duck_ident(x_cols[keyed])
    )
  }
  y_rest <- setdiff(names(yn$schema), on$y)
  out <- names(node$schema)
  select <- paste(
    paste(
      c(x_expr, paste0("ry.", duck_ident(y_rest))),
      "AS",
      duck_ident(out)
    ),
    collapse = ", "
  )
  part <- function(n, o1, o2, body) {
    sprintf(
      'SELECT %s, %d AS ".zt_part", %s AS ".zt_o1", %s AS ".zt_o2" %s',
      select,
      n,
      o1,
      o2,
      body
    )
  }
  xr <- 'lx.".zt_row"'
  yr <- 'ry.".zt_row"'
  left <- part(
    0L,
    xr,
    yr,
    sprintf(
      paste(
        'FROM (%s) AS lx LEFT JOIN (%s) AS pk ON pk.xr = lx.".zt_row"',
        'LEFT JOIN (%s) AS ry ON ry.".zt_row" = pk.yr'
      ),
      xs,
      picked,
      ys
    )
  )
  body <- switch(
    how,
    inner = part(
      0L,
      xr,
      yr,
      sprintf(
        paste(
          'FROM (%s) AS pk JOIN (%s) AS lx ON lx.".zt_row" = pk.xr',
          'JOIN (%s) AS ry ON ry.".zt_row" = pk.yr'
        ),
        picked,
        xs,
        ys
      )
    ),
    left = left,
    right = part(
      0L,
      yr,
      xr,
      sprintf(
        paste(
          'FROM (%s) AS ry LEFT JOIN (%s) AS pk ON pk.yr = ry.".zt_row"',
          'LEFT JOIN (%s) AS lx ON lx.".zt_row" = pk.xr'
        ),
        ys,
        picked,
        xs
      )
    ),
    full = paste(
      left,
      "UNION ALL",
      part(
        1L,
        yr,
        "NULL",
        sprintf(
          paste(
            "FROM (%s) AS ry LEFT JOIN (%s) AS lx ON FALSE",
            'WHERE ry.".zt_row" NOT IN (SELECT yr FROM (%s) AS pk)'
          ),
          ys,
          xs,
          picked
        )
      )
    ),
    stop("duck_join_sql() has no join ", how, call. = FALSE)
  )
  list(
    sql = sprintf(
      paste(
        "SELECT %s, row_number() OVER (ORDER BY \".zt_part\", \".zt_o1\",",
        "\".zt_o2\" NULLS FIRST) AS \".zt_row\" FROM (%s) AS j"
      ),
      paste(duck_ident(out), collapse = ", "),
      body
    ),
    check = check
  )
}

# A golden input as the data frame DuckDB reads, with each row's position.
duck_frame <- function(spec) {
  cols <- spec$columns
  df <- as.data.frame(cols, stringsAsFactors = FALSE, optional = TRUE)
  if (!length(cols)) {
    df <- data.frame(row.names = integer())
  }
  df[[".zt_row"]] <- seq_len(nrow(df))
  for (name in names(df)) {
    if (is.character(df[[name]])) {
      df[[name]] <- enc2utf8(df[[name]])
    }
  }
  df
}

# Runs a golden case on DuckDB, each input registered under its name:
# list(sql, result); list(sql, error) when DuckDB raises one, or "multiple"
# when a join's check finds a row in two pairs under multiple = "error"
# (zutable_multiple_error). The plan is zt_plan()'s on the inputs'
# schemas: made before any data is read, also for an input on which
# zutable raises a value error.
duck_run <- function(con, plan, case, emit) {
  schemas <- lapply(case$input, golden_schema)
  if (length(schemas) == 1L) {
    schemas <- schemas[[1L]]
  }
  q <- duck_plan_sql(zutable::zt_plan(plan, schemas)$nodes, emit)
  for (name in names(case$input)) {
    duckdb::duckdb_register(
      con,
      name,
      duck_frame(case$input[[name]]),
      overwrite = TRUE
    )
  }
  on.exit(
    for (name in names(case$input)) {
      duckdb::duckdb_unregister(con, name)
    },
    add = TRUE
  )
  tryCatch(
    {
      for (check in q$checks) {
        if (DBI::dbGetQuery(con, check)[[1L]] > 1) {
          return(list(sql = check, error = "multiple"))
        }
      }
      list(sql = q$sql, result = DBI::dbGetQuery(con, q$sql))
    },
    error = function(e) list(sql = q$sql, error = conditionMessage(e))
  )
}
