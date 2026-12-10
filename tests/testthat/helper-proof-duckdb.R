# The DuckDB oracle (design §7): a golden plan run through zutable's SQL
# emitter on DuckDB, compared with the rows the Lean model computed.
#
# zutable exports no entry point to its emitter yet (its design §11.4, After
# 0.1.0), so these helpers call its internal zt_sql_expr() through
# getFromNamespace(), by the maintainer's choice of 2026-12-10, until it
# does; a zutable refactor can break them, and then the DuckDB tests skip
# naming the function. Only the tests use it, never R/.
#
# zt_sql_expr() spells one typed expression of a plan. The plan record
# (zutable's "plan" attribute, D51) gives the steps, and the record of the
# bracket a bracket reads; duck_sql() puts the emitted expressions into one
# SELECT per step, having's in a column of the aggregate's SELECT that a
# WHERE then tests, keeping each input row's
# position in ".zt_row", which zutable's first() and last() order by and
# which gives the result zutable's row order (D22): input order, and groups
# in order of first appearance.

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

# An in-memory DuckDB connection, closed when `env` ends. Where duckdb
# can, it keeps its extension and secret store in a temporary directory,
# not in the user's home.
duck_connect <- function(env = parent.frame()) {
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

# The SQL of a plan record over the table "x", one subquery per step, after
# those of the record it reads (a bracket on a bracket's result).
duck_sql <- function(rec, emit) {
  sprintf(
    'SELECT %s FROM (%s) AS q ORDER BY ".zt_row"',
    paste(duck_ident(names(rec$schema)), collapse = ", "),
    duck_from(rec, emit)
  )
}

# having's expression with each name it reads from the result, outside an
# aggregate, replaced by the result column's expression (zutable D52, as
# amended by its #123), so it can be emitted in the step's SELECT.
duck_having <- function(node, step, inside = FALSE) {
  if (
    identical(node$kind, "col") &&
      !inside &&
      node$name %in% names(step$schema)
  ) {
    return(
      if (node$name %in% names(step$by)) {
        step$by[[node$name]]
      } else {
        step$exprs[[node$name]]
      }
    )
  }
  if (identical(node$kind, "call")) {
    inside <- inside || node$fn %in% vocab_aggregates
    node$args <- lapply(node$args, duck_having, step = step, inside = inside)
  }
  node
}

duck_from <- function(rec, emit) {
  parent <- rec$source$parent
  from <- if (identical(rec$source$kind, "table") && !is.null(parent)) {
    duck_from(parent, emit)
  } else {
    'SELECT * FROM "x"'
  }
  for (step in rec$steps) {
    cols <- names(step$schema)
    from <- switch(
      step$op,
      filter = sprintf(
        "SELECT * FROM (%s) AS q WHERE %s",
        from,
        emit(step$predicate)
      ),
      project = sprintf(
        'SELECT %s, ".zt_row" FROM (%s) AS q',
        paste(
          vapply(
            cols,
            function(n) {
              paste(emit(step$exprs[[n]]), "AS", duck_ident(n))
            },
            ""
          ),
          collapse = ", "
        ),
        from
      ),
      aggregate = {
        exprs <- vapply(
          cols,
          function(n) {
            node <- if (n %in% names(step$by)) step$by[[n]] else step$exprs[[n]]
            paste(emit(node), "AS", duck_ident(n))
          },
          ""
        )
        if (!is.null(step$having)) {
          exprs <- c(
            exprs,
            paste(emit(duck_having(step$having, step)), 'AS ".zt_keep"')
          )
        }
        sql <- if (length(step$by)) {
          keys <- vapply(step$by, emit, "")
          sprintf(
            'SELECT %s, min(".zt_row") AS ".zt_row" FROM (%s) AS q GROUP BY %s',
            paste(exprs, collapse = ", "),
            from,
            paste(keys, collapse = ", ")
          )
        } else {
          sprintf(
            'SELECT %s, 1 AS ".zt_row" FROM (%s) AS q',
            paste(exprs, collapse = ", "),
            from
          )
        }
        if (is.null(step$having)) {
          sql
        } else {
          sprintf('SELECT * FROM (%s) AS q WHERE ".zt_keep"', sql)
        }
      },
      stop("duck_sql() has no step ", step$op, call. = FALSE)
    )
  }
  from
}

# The plan record of `plan` on a golden input's schema: the plan is made
# before any data is read, so a zero-row table gives it, also for an input
# on which zutable raises a value error.
duck_plan_record <- function(plan, spec) {
  spec$columns <- lapply(spec$columns, function(x) x[0L])
  attr(plan(golden_table(spec)), "plan", exact = TRUE)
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

# Runs a golden case on DuckDB: list(sql, result), or list(sql, error)
# when DuckDB raises one.
duck_run <- function(con, plan, case, emit) {
  sql <- duck_sql(duck_plan_record(plan, case$input$x), emit)
  duckdb::duckdb_register(con, "x", duck_frame(case$input$x), overwrite = TRUE)
  on.exit(duckdb::duckdb_unregister(con, "x"), add = TRUE)
  tryCatch(
    list(sql = sql, result = DBI::dbGetQuery(con, sql)),
    error = function(e) list(sql = sql, error = conditionMessage(e))
  )
}
