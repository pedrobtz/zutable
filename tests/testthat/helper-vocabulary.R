# Typed sample columns for the vocabulary's tests: NA, NaN, -0, the
# infinities, empty strings and non-ASCII text among ordinary values.
vocab_type_of <- function(id) {
  switch(id,
    timestamp = zt_timestamp("us", "UTC"),
    enum = zt_type("enum", levels = c("lo", "hi")),
    list = zt_type("list", value = zt_type("int32")),
    struct = zt_type("struct", fields = list(a = new_field("a", zt_type("int32")))),
    zt_type(id)
  )
}

vocab_sample <- function(id, n) {
  pick <- function(pool) pool[sample.int(length(pool), n, replace = TRUE)]
  switch(id,
    bool = pick(c(TRUE, FALSE, NA)),
    int32 = pick(c(-7L, -3L, -1L, 0L, 1L, 2L, 5L, 12L, NA)),
    float64 = pick(c(-2.5, -1, -0, 0, 0.5, 1, 3.75, 1e10, NaN, NA, Inf, -Inf)),
    # U+FFFF and U+FFFE are noncharacters R's case mapping refuses (#129).
    string = pick(c("a", "B", "ab", "", " x y ", "café", "Zz", "a%b",
                    "Été", "\uffff", "a\ufffeB", NA)),
    date = pick(as.Date("2026-01-01") + c(-400L, -1L, 0L, 31L, 59L, 200L, NA)),
    timestamp = pick(.POSIXct(1767225600 + c(-86400.5, 0, 3600.25, 7 * 86400,
                                             NA), "UTC")),
    enum = pick(factor(c("lo", "hi", NA), levels = c("lo", "hi"))),
    binary = pick(list(as.raw(1:2), raw(), NULL)),
    list = pick(list(1:2, NULL, 3L)),
    NULL
  )
}

vocab_columns <- function(ids, n) {
  if (!length(ids)) return(list())
  cols <- lapply(ids, vocab_sample, n = n)
  names(cols) <- paste0("c", seq_along(ids))
  cols
}

vocab_schema <- function(ids) {
  if (!length(ids)) return(new_schema())
  fields <- lapply(seq_along(ids), function(i) {
    new_field(paste0("c", i), vocab_type_of(ids[[i]]))
  })
  new_schema(fields)
}

# The call `fn(c1, c2, ...)` typed against columns of `ids`.
vocab_node <- function(fn, ids) {
  s <- vocab_schema(ids)
  args <- lapply(names(s), as.name)
  zt_translate(as.call(c(as.name(fn), args)), s, environment())
}

duck_compare <- function(con, node, cols, n, aggregate) {
  df <- as.data.frame(cols, stringsAsFactors = FALSE)
  if (!length(cols)) df <- data.frame(row.names = seq_len(n))
  df[[".zt_row"]] <- seq_len(n)
  duckdb::duckdb_register(con, "t", df, overwrite = TRUE)
  on.exit(duckdb::duckdb_unregister(con, "t"))
  sql <- sprintf("SELECT %s AS r FROM t%s", zt_sql_expr(node),
                 if (aggregate) "" else ' ORDER BY ".zt_row"')
  # Local first: an input it refuses with a value error is not compared.
  want <- zt_eval(node, cols, n)
  got <- DBI::dbGetQuery(con, sql)$r
  list(sql = sql, got = got, want = want)
}

same_values <- function(want, got, type) {
  if (type$id == "float64") {
    w <- as.double(want)
    g <- as.double(got)
    if (length(w) != length(g)) return(FALSE)
    if (!identical(is.na(w) & !is.nan(w), is.na(g) & !is.nan(g))) return(FALSE)
    if (!identical(is.nan(w), is.nan(g))) return(FALSE)
    ok <- !is.na(w)
    return(isTRUE(all.equal(w[ok], g[ok], tolerance = 1e-12)) || !any(ok))
  }
  if (type$id == "date") return(identical(as.double(want), as.double(got)))
  if (type$id == "timestamp") {
    return(isTRUE(all.equal(as.double(want), as.double(got), tolerance = 0)))
  }
  if (type$id == "enum") return(identical(as.character(want), as.character(got)))
  if (type$id == "string") return(identical(enc2utf8(want), enc2utf8(got)))
  identical(want, got)
}

# A signature's argument ids with each type variable given one concrete id.
sig_instances <- function(s) {
  ids <- s$args
  if (isTRUE(s$variadic)) ids <- c(ids, ids[[length(ids)]])
  if (!any(ids == "T")) return(list(ids))
  ts <- intersect(s$T, c("bool", "int32", "float64", "string", "date",
                         "timestamp", "enum"))
  lapply(ts, function(t) replace(ids, ids == "T", t))
}

# The rows where local and DuckDB differ, with their inputs.
diff_info <- function(fn, ids, cols, res, type) {
  w <- res$want
  g <- res$got
  rows <- integer()
  if (length(w) == length(g) && length(w) > 1L) {
    for (i in seq_along(w)) {
      if (!same_values(zt_take(w, i), zt_take(g, i), type)) rows <- c(rows, i)
    }
  }
  show <- function(v) paste(format(v), collapse = " | ")
  lines <- vapply(head(rows, 5L), function(i) {
    args <- vapply(cols, function(c) show(zt_take(c, i)), "")
    sprintf("  row %d: (%s) local %s, duckdb %s", i, paste(args, collapse = ", "),
            show(zt_take(w, i)), show(zt_take(g, i)))
  }, "")
  paste(c(sprintf("%s(%s): %s", fn, paste(ids, collapse = ", "), res$sql), lines),
        collapse = "\n")
}

sql_args <- c("bool", "int32", "float64", "string", "date", "timestamp", "enum")

typing_ids <- c("bool", "int32", "float64", "string", "date", "timestamp",
                "enum", "binary", "list")

# The independent reading of a signature, for typed (non-literal) columns.
sig_accepts <- function(s, ids) {
  want <- s$args
  if (isTRUE(s$variadic)) {
    if (length(ids) < length(want)) return(NULL)
    want <- c(want, rep(want[[length(want)]], length(ids) - length(want)))
  }
  if (length(want) != length(ids)) return(NULL)
  tslots <- which(want == "T")
  if (length(tslots)) {
    tid <- ids[[tslots[[1L]]]]
    if (any(ids[tslots] != tid)) return(NULL)
    if (!is.null(s$T) && !tid %in% s$T) return(NULL)
    want[tslots] <- tid
  }
  if (any(want != ids)) return(NULL)
  types <- lapply(ids, vocab_type_of)
  if (!is.null(s$check) && !isTRUE(s$check(types))) return(NULL)
  r <- s$result
  if (is.function(r)) return(r(types))
  if (identical(r, "T")) return(types[[tslots[[1L]]]])
  if (startsWith(r, "arg")) return(types[[as.integer(substring(r, 4L))]])
  zt_type(r)
}

ev <- function(.expr, ...) {
  cols <- list(...)
  s <- infer_schema(as.data.frame(cols, stringsAsFactors = FALSE))
  n <- if (length(cols)) zt_nrow_of(cols[[1L]]) else 0L
  zt_eval(zt_translate(.expr, s, parent.frame()), cols, n)
}

ec <- function(x, to) {
  s <- new_schema(list(new_field("x", infer_type(x))))
  node <- zt_translate(bquote(cast(x, .(to))), s, environment())
  zt_eval(node, list(x = x), zt_nrow_of(x))
}

# A DuckDB connection for the oracle tests that never touches the network:
# no extension is installed or loaded on demand (a test must not download,
# and valgrind sees DuckDB's HTTP client otherwise).
duck_connect <- function() {
  DBI::dbConnect(duckdb::duckdb(config = list(
    autoinstall_known_extensions = "false",
    autoload_known_extensions = "false"
  )))
}

# A DuckDB connection with its ICU extension, for the oracles of zoned time
# (#78), disconnected when `env` ends. ICU is loaded from DuckDB's local
# extension directory when it is there, and the test skips when it is not;
# with ZUTABLE_DUCKDB_ICU=true (the native coverage job's run sets it) it
# is installed over the network first, never on CRAN, and failing to load
# it is a failure, so that leg cannot skip in silence.
duck_connect_icu <- function(env = parent.frame()) {
  testthat::skip_if_not_installed("duckdb")
  testthat::skip_if_not_installed("DBI")
  con <- duck_connect()
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE), envir = env)
  required <- identical(Sys.getenv("ZUTABLE_DUCKDB_ICU"), "true")
  if (required) {
    testthat::skip_on_cran()
    DBI::dbExecute(con, "INSTALL icu")
  }
  ok <- tryCatch({
    DBI::dbExecute(con, "LOAD icu")
    TRUE
  }, error = function(e) if (required) stop(e) else FALSE)
  testthat::skip_if_not(ok, "DuckDB's ICU extension is not available offline")
  con
}

# The rows where DuckDB's ICU truncates to an instant after its input,
# which D63 does not: a wall time in a repeated (fall-back) hour ICU takes
# at the later offset, where D63 keeps the input's, so the two agree on
# the wall clock; and a wall time in a gap ICU reads at the offset from
# before the change, where D63 takes the first instant after the gap.
# There zutable's answer is not after the input and is one of those two;
# elsewhere the two agree exactly. Returns which rows differ.
expect_trunc_matches_icu <- function(got_us, icu_us, input_us, tz, info) {
  later <- !is.na(icu_us) & icu_us > input_us
  expect_identical(got_us[!later], icu_us[!later], info = info)
  if (any(later)) {
    at <- function(us) .POSIXct(us / 1e6, tz)
    wall <- function(us) format(at(us), "%Y-%m-%d %H:%M:%OS6")
    offset <- function(us) as.POSIXlt(at(us))$gmtoff
    g <- got_us[later]
    expect_true(all(g <= input_us[later]), info = info)
    same_wall <- wall(g) == wall(icu_us[later])
    gap_end <- offset(g - 1e6) != offset(g)
    expect_true(all(same_wall | gap_end), info = info)
  }
  later
}

# Truncation in a zone across DST, each answer computed by hand from D63:
# the local wall clock; a wall time in a gap is the first instant after
# it; a repeated one keeps the input's offset when it exists there, else
# the earlier. Inputs and answers are UTC instants.
dst_cases <- function() {
  u <- c("second", "minute", "hour", "day", "week", "month", "quarter", "year")
  row <- function(tz, at, ...) {
    want <- c(...)
    stopifnot(identical(names(want), u))
    list(tz = tz, at = at, want = want)
  }
  list(
    # New York, fall-back 2018-11-04 06:00 UTC: 01:30 EDT, then 01:30 EST.
    row("America/New_York", "2018-11-04 05:30:00",
        second = "2018-11-04 05:30:00", minute = "2018-11-04 05:30:00",
        hour = "2018-11-04 05:00:00", day = "2018-11-04 04:00:00",
        week = "2018-10-29 04:00:00", month = "2018-11-01 04:00:00",
        quarter = "2018-10-01 04:00:00", year = "2018-01-01 05:00:00"),
    row("America/New_York", "2018-11-04 06:30:00",
        second = "2018-11-04 06:30:00", minute = "2018-11-04 06:30:00",
        hour = "2018-11-04 06:00:00", day = "2018-11-04 04:00:00",
        week = "2018-10-29 04:00:00", month = "2018-11-01 04:00:00",
        quarter = "2018-10-01 04:00:00", year = "2018-01-01 05:00:00"),
    row("America/New_York", "2018-11-04 06:59:59.75",
        second = "2018-11-04 06:59:59", minute = "2018-11-04 06:59:00",
        hour = "2018-11-04 06:00:00", day = "2018-11-04 04:00:00",
        week = "2018-10-29 04:00:00", month = "2018-11-01 04:00:00",
        quarter = "2018-10-01 04:00:00", year = "2018-01-01 05:00:00"),
    # New York, spring-forward 2018-03-11 07:00 UTC: 03:30 EDT.
    row("America/New_York", "2018-03-11 07:30:00",
        second = "2018-03-11 07:30:00", minute = "2018-03-11 07:30:00",
        hour = "2018-03-11 07:00:00", day = "2018-03-11 05:00:00",
        week = "2018-03-05 05:00:00", month = "2018-03-01 05:00:00",
        quarter = "2018-01-01 05:00:00", year = "2018-01-01 05:00:00"),
    # Sao Paulo, spring-forward at midnight 2018-11-04 03:00 UTC: that
    # day's midnight does not exist, so the day starts at 01:00 -02.
    row("America/Sao_Paulo", "2018-11-04 15:00:00",
        second = "2018-11-04 15:00:00", minute = "2018-11-04 15:00:00",
        hour = "2018-11-04 15:00:00", day = "2018-11-04 03:00:00",
        week = "2018-10-29 03:00:00", month = "2018-11-01 03:00:00",
        quarter = "2018-10-01 03:00:00", year = "2018-01-01 02:00:00"),
    # Sao Paulo, fall-back 2019-02-17 02:00 UTC: 23:30 -02, then 23:30 -03
    # on 2019-02-16 (a Saturday).
    row("America/Sao_Paulo", "2019-02-17 01:30:00",
        second = "2019-02-17 01:30:00", minute = "2019-02-17 01:30:00",
        hour = "2019-02-17 01:00:00", day = "2019-02-16 02:00:00",
        week = "2019-02-11 02:00:00", month = "2019-02-01 02:00:00",
        quarter = "2019-01-01 02:00:00", year = "2019-01-01 02:00:00"),
    row("America/Sao_Paulo", "2019-02-17 02:30:00",
        second = "2019-02-17 02:30:00", minute = "2019-02-17 02:30:00",
        hour = "2019-02-17 02:00:00", day = "2019-02-16 02:00:00",
        week = "2019-02-11 02:00:00", month = "2019-02-01 02:00:00",
        quarter = "2019-01-01 02:00:00", year = "2019-01-01 02:00:00"),
    # London, fall-back 2018-10-28 01:00 UTC (a Sunday): 01:30 BST, then
    # 01:30 GMT.
    row("Europe/London", "2018-10-28 00:30:00",
        second = "2018-10-28 00:30:00", minute = "2018-10-28 00:30:00",
        hour = "2018-10-28 00:00:00", day = "2018-10-27 23:00:00",
        week = "2018-10-21 23:00:00", month = "2018-09-30 23:00:00",
        quarter = "2018-09-30 23:00:00", year = "2018-01-01 00:00:00"),
    row("Europe/London", "2018-10-28 01:30:00",
        second = "2018-10-28 01:30:00", minute = "2018-10-28 01:30:00",
        hour = "2018-10-28 01:00:00", day = "2018-10-27 23:00:00",
        week = "2018-10-21 23:00:00", month = "2018-09-30 23:00:00",
        quarter = "2018-09-30 23:00:00", year = "2018-01-01 00:00:00"),
    # London, spring-forward 2018-03-25 01:00 UTC (a Sunday): 02:30 BST.
    row("Europe/London", "2018-03-25 01:30:00",
        second = "2018-03-25 01:30:00", minute = "2018-03-25 01:30:00",
        hour = "2018-03-25 01:00:00", day = "2018-03-25 00:00:00",
        week = "2018-03-19 00:00:00", month = "2018-03-01 00:00:00",
        quarter = "2018-01-01 00:00:00", year = "2018-01-01 00:00:00"),
    # Lord Howe, half-hour spring-forward 2018-10-06 15:30 UTC (02:00
    # +10:30 to 02:30 +11): 02:45 +11's hour, 02:00, is in the gap.
    row("Australia/Lord_Howe", "2018-10-06 15:45:00",
        second = "2018-10-06 15:45:00", minute = "2018-10-06 15:45:00",
        hour = "2018-10-06 15:30:00", day = "2018-10-06 13:30:00",
        week = "2018-09-30 13:30:00", month = "2018-09-30 13:30:00",
        quarter = "2018-09-30 13:30:00", year = "2017-12-31 13:00:00"),
    # Lord Howe, half-hour fall-back 2018-03-31 15:00 UTC (02:00 +11 to
    # 01:30 +10:30): 01:45 +11, then 01:45 +10:30, whose hour 01:00 exists
    # only at +11.
    row("Australia/Lord_Howe", "2018-03-31 14:45:00",
        second = "2018-03-31 14:45:00", minute = "2018-03-31 14:45:00",
        hour = "2018-03-31 14:00:00", day = "2018-03-31 13:00:00",
        week = "2018-03-25 13:00:00", month = "2018-03-31 13:00:00",
        quarter = "2018-03-31 13:00:00", year = "2017-12-31 13:00:00"),
    row("Australia/Lord_Howe", "2018-03-31 15:20:30.5",
        second = "2018-03-31 15:20:30", minute = "2018-03-31 15:20:00",
        hour = "2018-03-31 14:00:00", day = "2018-03-31 13:00:00",
        week = "2018-03-25 13:00:00", month = "2018-03-31 13:00:00",
        quarter = "2018-03-31 13:00:00", year = "2017-12-31 13:00:00")
  )
}

utc <- function(s) as.double(as.POSIXct(s, tz = "UTC", format = "%Y-%m-%d %H:%M:%OS"))

# The date range of D66 (#128), written out here rather than read from the
# package: whole days within 2^31 - 2 of 1970-01-01.
date_limit <- function() 2^31 - 2

days_date <- function(days) structure(as.double(days), class = "Date")

# One expression over one row, run locally and as SQL in DuckDB: each
# side's value, or NULL where it raised an error (locally a value error,
# which is the only error the local side may raise here).
duck_outcome <- function(con, node, cols) {
  df <- as.data.frame(cols, stringsAsFactors = FALSE)
  duckdb::duckdb_register(con, "one", df, overwrite = TRUE)
  on.exit(duckdb::duckdb_unregister(con, "one"))
  sql <- sprintf("SELECT %s AS r FROM one", zt_sql_expr(node))
  local <- tryCatch(zt_eval(node, cols, 1L), zutable_value_error = function(e) NULL)
  duck <- tryCatch(DBI::dbGetQuery(con, sql)$r, error = function(e) NULL)
  list(sql = sql, local = local, duck = duck)
}

show_outcome <- function(x) {
  if (is.null(x)) "an error" else paste(format(x), collapse = " ")
}

# Values of each type at the edges a cast() can refuse (#121, #127, #132):
# text DuckDB's CAST reads and the local executor does not, or the other
# way round; doubles that are not whole or not within int32; dates past
# years 0000 to 9999 and past the range of a timestamp; instants with a
# part finer than a target unit.
cast_edges <- function(id, to = NULL) {
  if (id == "string" && !is.null(to)) return(cast_text_edges(to))
  switch(id,
    string = c(
      "true", "t", "TRUE", "T", " t ", "\tFalse\n", "f", "yes", "no", "1", "0",
      "tru", "", " ", "\u017f", "fal\u017fe",
      "12", "+5", "-5", "007", " 12 ", "1.5", "1e3", "1.0", "2147483647",
      "-2147483647", "2147483648", "-2147483648", "99999999999999999999",
      "1_000", "0x10", "1,5", "\v1", "\f1",
      ".5", "5.", "1.e5", "+.5e-3", "1E5", "1e+5", "1e", "e5", ".", "+",
      "1e400", "-1e400", "1e-400", "2e-324", "3e-324", "1e-320", "0e999",
      "inf", "+inf", "-Infinity", "INF", "nan", "NaN", "-nan", "nan(1)", "infin",
      "2026-01-01", "26-01-01", " 2026-01-01", "2026-1-01", "2026-01-01 ",
      "2026-02-30", "2024-02-29", "0000-01-01", "0001-01-01", "9999-12-31",
      "2026-01-01 10:00", "2026-01-01T10:00:30.5", "2026-01-01 10:00:30.123456",
      "2026-01-01 10:00:30.1234567", "2026-01-01 24:00", "2026-01-01 23:60",
      "2026-01-01 10:00:60", "2026-01-01 10", "2026-01-01 10:00:00+02",
      "2026-01-01 10:00:00Z", "3000-01-01", "1600-01-01 00:00",
      "\uffff", "t\uffff", "\u0661", NA
    ),
    float64 = c(0.5, 1.5, -2.5, -0, 0, 1, -1, 2147483647, -2147483647,
                2147483648, -2147483648, 2147483646.5, 1e10, 1e-300, Inf,
                -Inf, NaN, NA),
    int32 = c(-2147483647L, 2147483647L, -1L, 0L, 1L, 7L, NA),
    bool = c(TRUE, FALSE, NA),
    # Years -1, 0, 1, 9999 and 10000; the ends of D66's range; and either
    # side of 2^33 seconds from 1970, a timestamp's range here.
    date = days_date(c(-719529, -719528, -719162, -1, 0, 20454, 2932896,
                       2932897, 99420, 99421, -99420, -99421,
                       date_limit(), -date_limit(), NA)),
    timestamp = .POSIXct(c(0, 1.5, -1.5, 1767225600.123456, 1767225600.001,
                           -0.000001, 2^33 - 1, -(2^33 - 1), NA), "UTC")
  )
}

# The cast() targets a value of `from` can be sent to DuckDB with: every
# pair of zt_cast_targets but enum (no SQL spelling yet) and int64 (in
# zuint), with UTC timestamps of each unit (the emitter spells a zoned
# one as a zoneless TIMESTAMP).
cast_sql_targets <- function(from) {
  to <- setdiff(zt_cast_targets[[from]], c("enum", "int64"))
  out <- lapply(setdiff(to, "timestamp"), zt_type)
  if ("timestamp" %in% to) {
    out <- c(out, lapply(c("s", "ms", "us"), function(u) zt_timestamp(u, "UTC")))
  }
  out
}

# One expression over many rows, locally and in DuckDB, with each row's
# outcome a value or an error (#120, #121). Locally each row runs alone,
# since one value error stops the whole vector. The rows that give a value
# go to DuckDB together and must give the same values; each row that is a
# value error goes alone and must fail there too. Returns the rows
# compared. `label(i)` describes row i; `same(want, got)` compares values.
duck_agree <- function(con, node, cols, label, same) {
  n <- zt_nrow_of(cols[[1L]])
  rows <- function(i) lapply(cols, zt_take, i)
  # The rows that are value errors, found by halving: a set of rows that
  # runs whole has none.
  errors <- function(idx) {
    if (!length(idx)) return(integer())
    runs <- !is.null(tryCatch(zt_eval(node, rows(idx), length(idx)),
                              zutable_value_error = function(e) NULL))
    if (runs) return(integer())
    if (length(idx) == 1L) return(idx)
    half <- seq_len(length(idx) %/% 2L)
    c(errors(idx[half]), errors(idx[-half]))
  }
  fails <- seq_len(n) %in% errors(seq_len(n))
  ok <- which(!fails)
  if (length(ok)) {
    df <- as.data.frame(rows(ok), stringsAsFactors = FALSE)
    df[[".zt_row"]] <- seq_along(ok)
    duckdb::duckdb_register(con, "many", df, overwrite = TRUE)
    sql <- sprintf('SELECT %s AS r FROM many ORDER BY ".zt_row"', zt_sql_expr(node))
    got <- tryCatch(DBI::dbGetQuery(con, sql)$r, error = function(e) conditionMessage(e))
    duckdb::duckdb_unregister(con, "many")
    want <- zt_eval(node, rows(ok), length(ok))
    if (is.character(got) && !identical(node$type$id, "string") || length(got) != length(ok)) {
      testthat::fail(sprintf("DuckDB failed on rows that are values locally (%s):\n%s\n%s",
                             paste(vapply(head(ok, 5L), label, ""), collapse = "; "),
                             paste(got, collapse = " "), sql))
    } else {
      for (k in seq_along(ok)) {
        w <- zt_take(want, k)
        g <- zt_take(got, k)
        testthat::expect_true(same(w, g), info = sprintf(
          "%s: local %s, duckdb %s\n%s", label(ok[[k]]), show_outcome(w), show_outcome(g), sql))
      }
    }
  }
  # Each row that fails locally goes alone, its values written into the
  # query as literals, so no table is registered for it.
  types <- lapply(cols, infer_type)
  for (i in which(fails)) {
    one <- rows(i)
    lits <- vapply(names(one), function(nm) {
      sprintf("%s AS %s", zt_sql_literal(one[[nm]], types[[nm]]), zt_sql_ident(nm))
    }, "")
    sql <- sprintf("SELECT %s AS r FROM (SELECT %s)", zt_sql_expr(node),
                   paste(lits, collapse = ", "))
    duck <- tryCatch(DBI::dbGetQuery(con, sql)$r, error = function(e) NULL)
    testthat::expect_null(duck, info = sprintf(
      "%s: local a value error, duckdb %s\n%s", label(i), show_outcome(duck), sql))
  }
  n
}

# The text edges for one target type: those its reader and DuckDB's might
# take differently, its neighbours' (a number for a bool, a date for a
# timestamp), and text no reader takes.
cast_text_edges <- function(to) {
  all <- cast_edges("string")
  common <- c("", " ", "\uffff", "t\uffff", "\u0661", "1", "2026-01-01", NA)
  bool <- c("true", "t", "TRUE", "T", " t ", "\tFalse\n", "f", "yes", "no", "0",
            "tru", "\u017f", "fal\u017fe")
  int <- c("12", "+5", "-5", "007", " 12 ", "1.5", "1e3", "1.0", "2147483647",
           "-2147483647", "2147483648", "-2147483648", "99999999999999999999",
           "1_000", "0x10", "1,5", "\v1", "\f1")
  dbl <- c(".5", "5.", "1.e5", "+.5e-3", "1E5", "1e+5", "1e", "e5", ".", "+",
           "1e400", "-1e400", "1e-400", "2e-324", "3e-324", "1e-320", "0e999",
           "inf", "+inf", "-Infinity", "INF", "nan", "NaN", "-nan", "nan(1)", "infin")
  day <- c("26-01-01", " 2026-01-01", "2026-1-01", "2026-01-01 ", "2026-02-30",
           "2024-02-29", "0000-01-01", "0001-01-01", "9999-12-31", "3000-01-01")
  ts <- c("2026-01-01 10:00", "2026-01-01T10:00:30.5", "2026-01-01 10:00:30.123456",
          "2026-01-01 10:00:30.1234567", "2026-01-01 24:00", "2026-01-01 23:60",
          "2026-01-01 10:00:60", "2026-01-01 10", "2026-01-01 10:00:00+02",
          "2026-01-01 10:00:00Z", "1600-01-01 00:00")
  pick <- switch(to$id,
    bool = c(bool, int[1:5]),
    int32 = c(int, dbl[1:12], bool[1:2]),
    float64 = c(dbl, int),
    date = c(day, ts[1:3], int[1:2]),
    timestamp = c(ts, day),
    c(bool[1:3], int[1:3], dbl[1:3], day[1:3])
  )
  out <- unique(c(common, pick))
  stopifnot(all(out %in% all))
  out
}
