# SQL text for a typed expression, in DuckDB's dialect, from the vocabulary
# table's spellings. This is the per-expression part of the emitter of
# design §11.4: the vocabulary is tested against DuckDB through it (§14).
# Numbers are written with sprintf(), which no session option changes.

zt_sql_ident <- function(x) paste0('"', gsub('"', '""', x, fixed = TRUE), '"')

# The emitter has no exported entry point yet; `call` is the one that will
# reach it (D62), NULL until then.
zt_sql_type <- function(type, call = NULL) {
  switch(type$id,
    bool = "BOOLEAN", int32 = "INTEGER", float64 = "DOUBLE",
    string = "VARCHAR", date = "DATE", int64 = "BIGINT",
    timestamp = "TIMESTAMP",
    zutable_abort("engine", sprintf("no SQL type for %s", format(type)), call = call)
  )
}

# A date literal; a year outside 0000 to 9999 as days from 1970, since SQL
# has no expanded ISO form (#58).
zt_sql_date <- function(v) {
  text <- zt_format_date(v)
  if (grepl("^[0-9]", text)) return(sprintf("DATE '%s'", text))
  sprintf("(DATE '1970-01-01' + CAST(%s AS INTEGER))", zt_c_format(unclass(v), "%.0f"))
}

# A double as C's snprintf() writes it in `format`, "%.17g" or "%.0f".
# Not sprintf(): R on Windows formats through trio, in long double, which
# on Windows arm64 is a double, so the digits past about the 16th are
# wrong there (#137).
zt_c_format <- function(x, format) {
  kind <- match(format, c("%.17g", "%.0f")) - 1L
  .Call(zt_format_c, as.double(x), kind)
}

zt_sql_literal <- function(value, type, call = NULL) {
  one <- function(v) {
    if (zt_is_null(v)) {
      return(sprintf("CAST(NULL AS %s)", zt_sql_type(type, call)))
    }
    switch(type$id,
      bool = if (isTRUE(v)) "TRUE" else "FALSE",
      int32 = sprintf("CAST(%d AS INTEGER)", v),
      float64 = if (is.nan(v)) "CAST('nan' AS DOUBLE)" else
        if (v == Inf) "CAST('inf' AS DOUBLE)" else
          if (v == -Inf) "CAST('-inf' AS DOUBLE)" else
            sprintf("CAST(%s AS DOUBLE)", zt_c_format(v, "%.17g")),
      string = zt_quote_sql_string(v),
      date = zt_sql_date(v),
      timestamp = sprintf("TIMESTAMP '%s'", zt_format_timestamp(v, "UTC")),
      enum = zt_quote_sql_string(as.character(v)),
      zutable_abort("engine", sprintf("no SQL literal for %s", format(type)), call = call)
    )
  }
  parts <- vapply(seq_along(value), function(i) one(zt_take(value, i)), "")
  if (length(parts) == 1L) parts else sprintf("(%s)", paste(parts, collapse = ", "))
}

zt_sql_expr <- function(node, call = NULL) {
  switch(node$kind,
    col = zt_sql_ident(node$name),
    lit = zt_sql_literal(node$value, node$type, call),
    r = zutable_abort("engine", paste(
      "an r() expression runs in the local executor only; it cannot be",
      "sent to an engine"
    ), call = call),
    call = {
      args <- vapply(node$args, zt_sql_expr, "", call = call)
      if (node$fn == "case") {
        k <- node$n_conds
        whens <- sprintf("WHEN %s THEN %s", args[seq_len(k)], args[k + seq_len(k)])
        return(sprintf("(CASE %s ELSE %s END)", paste(whens, collapse = " "),
                       args[[2L * k + 1L]]))
      }
      if (node$fn == "cast") {
        if (identical(node$type$id, "enum")) {
          zutable_abort("engine", "cast() to an enum has no SQL spelling yet", call = call)
        }
        return(zt_sql_cast(args[[1L]], node$args[[1L]]$type, node$type, call))
      }
      entry <- zt_vocab[[node$fn]]
      types <- lapply(node$args, function(a) a$type)
      entry$sql(args, types, node$type)
    }
  )
}

# --- cast() -----------------------------------------------------------------

# `body`, in which zt_v stands for `value`, with `value` written once: a
# lambda over a list of one, so that an argument used several times is not
# written several times, however deep the expression. NULL gives zt_v NULL.
zt_sql_let <- function(value, body) {
  sprintf("list_transform([%s], lambda zt_v: %s)[1]", value, body)
}

# A cast in DuckDB that accepts what the local executor accepts and errors
# on the rest (D68): DuckDB's own CAST reads more text, rounds a fraction to
# an INTEGER, holds -2^31 there, and writes a date before year 1 its own way
# (#120, #121, #127, #132). `cond` is the test, over zt_v, of a value the
# local executor can represent; a missing value stays missing.
zt_sql_checked <- function(value, cond, then, from, to) {
  zt_sql_let(value, sprintf(paste(
    "(CASE WHEN zt_v IS NULL THEN NULL WHEN %s THEN %s",
    "ELSE error('cast() from %s to %s: a value cannot be represented') END)"
  ), cond, then, format(from), format(to)))
}

zt_sql_ws <- "' ' || chr(9) || chr(13) || chr(10)"

zt_sql_cast <- function(arg, from, to, call = NULL) {
  f <- from$id
  t <- to$id
  plain <- sprintf("CAST(%s AS %s)", arg, zt_sql_type(to, call))
  # The text cast() reads, after trimming where the local executor trims.
  trimmed <- sprintf("trim(%s, %s)", arg, zt_sql_ws)
  if (f == "string") {
    return(switch(t,
      bool = zt_sql_let(trimmed, paste(
        "(CASE WHEN zt_v IS NULL THEN NULL",
        "WHEN regexp_full_match(zt_v, '[Tt]([Rr][Uu][Ee])?') THEN TRUE",
        "WHEN regexp_full_match(zt_v, '[Ff]([Aa][Ll][Ss][Ee])?') THEN FALSE",
        "ELSE error('cast() from string to bool: a value cannot be represented') END)"
      )),
      int32 = zt_sql_checked(trimmed, paste(
        "regexp_full_match(zt_v, '[+-]?[0-9]+')",
        "AND abs(TRY_CAST(zt_v AS DOUBLE)) <= 2147483647"
      ), "CAST(zt_v AS INTEGER)", from, to),
      # zufast's grammar: a sign, digits, a fraction and an exponent, or
      # inf, infinity or nan in any case; not overflowing to an infinity
      # and not underflowing to zero.
      float64 = zt_sql_checked(trimmed, paste(
        paste0("regexp_full_match(zt_v, '[+-]?(([0-9]+[.]?[0-9]*|[.][0-9]+)([eE][+-]?[0-9]+)?",
               "|[Ii][Nn][Ff]([Ii][Nn][Ii][Tt][Yy])?|[Nn][Aa][Nn])')"),
        "AND NOT (isinf(TRY_CAST(zt_v AS DOUBLE))",
        "AND regexp_matches(zt_v, '[0-9]'))",
        "AND NOT (TRY_CAST(zt_v AS DOUBLE) = 0",
        "AND regexp_matches(regexp_extract(zt_v, '^[^eE]*'), '[1-9]'))"
      ), "CAST(zt_v AS DOUBLE)", from, to),
      # The ISO forms of zt_lit_adapt() and zt_parse_timestamp(), untrimmed.
      date = zt_sql_checked(arg, paste(
        "regexp_full_match(zt_v, '[0-9]{4}-[0-9]{2}-[0-9]{2}')",
        "AND TRY_CAST(zt_v AS DATE) IS NOT NULL"
      ), "CAST(zt_v AS DATE)", from, to),
      timestamp = zt_sql_checked(arg, paste(
        paste0("regexp_full_match(zt_v, '[0-9]{4}-[0-9]{2}-[0-9]{2}",
               "([ T]([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9]([.][0-9]{1,6})?)?)?')"),
        "AND TRY_CAST(zt_v AS TIMESTAMP) IS NOT NULL",
        "AND", zt_sql_ts_in_range("TRY_CAST(zt_v AS TIMESTAMP)"),
        "AND", zt_sql_ts_whole("TRY_CAST(zt_v AS TIMESTAMP)", to)
      ), "CAST(zt_v AS TIMESTAMP)", from, to),
      plain
    ))
  }
  if (f == "float64" && t == "int32") {
    return(zt_sql_checked(arg, paste(
      "isfinite(zt_v) AND zt_v = trunc(zt_v) AND abs(zt_v) <= 2147483647"
    ), "CAST(zt_v AS INTEGER)", from, to))
  }
  if (f == "date" && t == "string") {
    # zt_format_date()'s text: YYYY-MM-DD for years 0000 to 9999, else a
    # sign and at least six digits, from the astronomical year DuckDB's
    # year() gives (its own text writes BC years).
    return(zt_sql_let(arg, paste(
      "printf(CASE WHEN year(zt_v) BETWEEN 0 AND 9999 THEN '%04d-%02d-%02d'",
      "ELSE '%+07d-%02d-%02d' END, year(zt_v), month(zt_v), day(zt_v))"
    )))
  }
  if (f == "date" && t == "timestamp") {
    return(zt_sql_checked(arg, zt_sql_ts_in_range("CAST(zt_v AS TIMESTAMP)"),
                          "CAST(zt_v AS TIMESTAMP)", from, to))
  }
  if (f == "timestamp" && t == "timestamp") {
    return(zt_sql_checked(arg, zt_sql_ts_whole("zt_v", to), "zt_v", from, to))
  }
  plain
}

# Within 2^33 seconds of 1970, where a POSIXct holds an exact microsecond
# (posixct_to_us(), #69).
zt_sql_ts_in_range <- function(ts) {
  sprintf("abs(epoch_us(%s)) < %s", ts, zt_c_format(zt_posixct_limit * 1e6, "%.0f"))
}

# No part finer than `to`'s unit (#59).
zt_sql_ts_whole <- function(ts, to) {
  step <- c(s = 1e6, ms = 1e3, us = 1)[[to$unit %||% "us"]]
  sprintf("epoch_us(%s) %% %s = 0", ts, zt_c_format(step, "%.0f"))
}
