# The closed vocabulary (design §7.1). Every function allowed in a clause is
# one entry of `zt_vocab`: its SQL name and R synonyms, the signatures it
# accepts, its result type, its NA rule, its implementation in the local
# executor, its spelling in DuckDB's SQL, and its lineage kind (§8.5 rule
# 4). The type checker, the executor, the SQL spelling, the documentation
# (?vocabulary) and the tests are all read from this one table.
#
# Semantics chosen where R and SQL differ (design D44 to D49): NaN is a
# value and NA the null; strings compare by bytes; aggregates follow SQL's
# null rules; `paste0()` propagates NA; `ifelse()` keeps R's NA condition,
# `case()` SQL's; `substr()` keeps R's (start, stop).

vocab_entry <- function(name, sigs, impl, sql, synonyms = character(),
                        kind = "scalar", nullable = "propagate",
                        lineage = if (kind == "aggregate") "aggregation" else
                          "transformation",
                        masking = FALSE, arg_names = character(),
                        doc = "") {
  list(name = name, synonyms = synonyms, sigs = sigs, impl = impl, sql = sql,
       kind = kind, nullable = nullable, lineage = lineage, masking = masking,
       arg_names = arg_names, doc = doc)
}

sig <- function(args, result, T = NULL, variadic = FALSE, check = NULL) {
  list(args = args, result = result, T = T, variadic = variadic,
       check = check)
}

zt_num <- c("int32", "float64")
zt_ordered <- c("bool", "int32", "float64", "string", "date", "timestamp")
zt_equatable <- c(zt_ordered, "enum")
zt_value_types <- c(zt_equatable, "binary", "list", "struct", "int64",
                    "decimal")

# Timestamps compare as instants, but a zoned one never with a zoneless one.
zt_same_zoning <- function(types) {
  ts <- Filter(function(t) identical(t$id, "timestamp"), types)
  length(unique(vapply(ts, function(t) is.null(t$tz), NA))) <= 1L
}

# --- helpers for implementations ---------------------------------------------

zt_int_result <- function(x) {
  bad <- !is.na(x) & abs(x) > .Machine$integer.max
  if (any(bad)) {
    zutable_abort("value", sprintf(
      "int32 overflow: %s is outside +/-(2^31 - 1); cast to float64 first",
      format(x[bad][[1L]], digits = 15L)
    ), call = zt_eval_call())
  }
  as.integer(x)
}

# NA wins over NaN: R's NA op NaN may give NaN, but a null operand gives
# a null result (D46, D47).
zt_na_wins <- function(out, a, b) {
  out[zt_is_null(a) | zt_is_null(b)] <- NA_real_
  out
}

# Byte-order comparison of strings, whatever the session's collation:
# ranks in radix (C-locale) order.
zt_str_rank <- function(a, b) {
  u <- sort(unique(c(a, b)), method = "radix", na.last = NA)
  list(match(a, u), match(b, u))
}

# Numeric order with NaN equal to itself and above every number (D45),
# NA propagating.
zt_compare <- function(op, a, b, ta, tb) {
  if (identical(ta$id, "string")) {
    r <- zt_str_rank(a, b)
    a <- r[[1L]]
    b <- r[[2L]]
  } else if (identical(ta$id, "enum")) {
    a <- as.character(a)
    b <- as.character(b)
    return(switch(op, `==` = a == b, `!=` = a != b))
  } else {
    a <- unclass(a)
    b <- unclass(b)
    attributes(a) <- NULL
    attributes(b) <- NULL
    if (is.double(a) || is.double(b)) {
      na <- zt_is_null(a) | zt_is_null(b)
      an <- is.nan(a)
      bn <- is.nan(b)
      a2 <- ifelse(an, Inf, a)
      b2 <- ifelse(bn, Inf, b)
      # Break the Inf tie between NaN and Inf: NaN is greater.
      ra <- an * 1
      rb <- bn * 1
      cmp <- sign(ifelse(a2 == b2, ra - rb, ifelse(a2 < b2, -1, 1)))
      out <- switch(op, `==` = cmp == 0, `!=` = cmp != 0, `<` = cmp < 0,
                    `<=` = cmp <= 0, `>` = cmp > 0, `>=` = cmp >= 0)
      out[na] <- NA
      return(out)
    }
  }
  do.call(op, list(a, b))
}

zt_cmp_entry <- function(op, sql_op, types) {
  sigs <- list(
    sig(c("T", "T"), "bool", T = types),
    sig(c("int32", "float64"), "bool"),
    sig(c("float64", "int32"), "bool"),
    sig(c("timestamp", "timestamp"), "bool", check = zt_same_zoning)
  )
  vocab_entry(
    op, sigs,
    impl = function(v, t, r, n) zt_compare(op, v[[1L]], v[[2L]], t[[1L]], t[[2L]]),
    sql = function(a, t, r) {
      sprintf("(%s %s %s)", a[[1L]], sql_op, a[[2L]])
    },
    doc = "comparison"
  )
}

zt_strip <- function(x) {
  attributes(x) <- NULL
  x
}

zt_as_date <- function(x) structure(as.double(x), class = "Date")

# A computed date, or a value error when it leaves the range of D66, as
# zt_int_result() is for int32.
zt_date_result <- function(x) {
  x <- as.double(x)
  bad <- !is.na(x) & abs(x) > zt_date_limit
  if (any(bad)) {
    zutable_abort("value", sprintf(paste(
      "date overflow: %s days from 1970-01-01 is outside +/-(2^31 - 2),",
      "the range of a date (years -5877641 to 5881580)"
    ), format(x[bad][[1L]], digits = 15L)), call = zt_eval_call())
  }
  zt_as_date(x)
}

zt_arith_entry <- function(op) {
  f <- match.fun(op)
  sigs <- list(
    sig(c("int32", "int32"), "int32"),
    sig(c("float64", "float64"), "float64"),
    sig(c("int32", "float64"), "float64"),
    sig(c("float64", "int32"), "float64")
  )
  if (op == "+") {
    sigs <- c(sigs, list(sig(c("date", "int32"), "date"),
                         sig(c("int32", "date"), "date")))
  }
  if (op == "-") {
    sigs <- c(sigs, list(sig(c("date", "int32"), "date"),
                         sig(c("date", "date"), "int32"),
                         sig("int32", "int32"), sig("float64", "float64")))
  }
  vocab_entry(
    op, sigs,
    impl = function(v, t, r, n) {
      if (length(v) == 1L) {
        return(if (r$id == "int32") zt_int_result(-as.double(v[[1L]])) else -v[[1L]])
      }
      a <- as.double(zt_strip(unclass(v[[1L]])))
      b <- as.double(zt_strip(unclass(v[[2L]])))
      out <- zt_na_wins(f(a, b), a, b)
      switch(r$id,
        int32 = zt_int_result(out),
        date = zt_date_result(out),
        out
      )
    },
    sql = function(a, t, r) {
      if (length(a) == 1L) return(sprintf("(- %s)", a[[1L]]))
      ids <- vapply(t, function(x) x$id, "")
      if (all(ids == "date") && op == "-") {
        # Two dates of D66 can be up to 2^32 - 4 days apart.
        return(zt_sql_int32(sprintf("CAST((%s - %s) AS BIGINT)", a[[1L]], a[[2L]])))
      }
      if (ids[[1L]] == "date") return(zt_sql_date_shift(a[[1L]], op, a[[2L]]))
      if (ids[[2L]] == "date") return(zt_sql_date_shift(a[[2L]], op, a[[1L]]))
      if (r$id == "int32") {
        # Computed in BIGINT and range-checked, as the local executor does.
        return(zt_sql_int32(sprintf("(CAST(%s AS BIGINT) %s %s)", a[[1L]], op, a[[2L]])))
      }
      sprintf("(CAST(%s AS DOUBLE) %s CAST(%s AS DOUBLE))", a[[1L]], op, a[[2L]])
    },
    doc = "arithmetic"
  )
}

# A function of one number. With `keep_int`, an int32 gives an int32:
# `int_f` computes it, and `int_sql` spells it (both the identity for floor()
# and ceiling(), which leave a whole number as it is; not for abs(), #117).
zt_num1 <- function(name, f, sqlf, synonyms = character(), keep_int = FALSE,
                    int_f = identity, int_sql = identity, doc = "") {
  sigs <- if (keep_int) {
    list(sig("int32", "int32"), sig("float64", "float64"))
  } else {
    list(sig("int32", "float64"), sig("float64", "float64"))
  }
  vocab_entry(name, sigs,
    impl = function(v, t, r, n) {
      x <- v[[1L]]
      if (r$id == "int32") return(int_f(x))
      suppressWarnings(f(as.double(x)))
    },
    sql = function(a, t, r) {
      if (r$id == "int32") return(int_sql(a[[1L]]))
      sqlf(sprintf("CAST(%s AS DOUBLE)", a[[1L]]))
    },
    synonyms = synonyms, doc = doc)
}

# round(x, digits) of an int32 (#118): a negative `digits` rounds to a
# multiple of 10^-digits, half to even on the exact value (R's own round()
# scales by an inexact power of ten and misses some ties, #134); any other
# leaves x as it is; a missing digits gives NA (D46). Exact in doubles: x
# and the multiple are whole numbers below 2^34, and below digits = -10
# every int32 is nearer 0 than 10^10, so the scale stops there. A result
# outside +/-(2^31 - 1) is an overflow, as for arithmetic.
zt_round_int <- function(x, d) {
  if (!length(x) || !length(d)) return(integer())
  m <- max(length(x), length(d))
  x <- rep_len(as.double(x), m)
  d <- rep_len(as.double(d), m)
  out <- x
  neg <- which(!is.na(x) & !is.na(d) & d < 0)
  if (length(neg)) {
    step <- 10^pmin(-d[neg], 10)
    q <- floor(x[neg] / step)
    rest <- x[neg] - q * step
    up <- 2 * rest > step | (2 * rest == step & q %% 2 != 0)
    out[neg] <- (q + up) * step
  }
  out[is.na(d)] <- NA_real_
  zt_int_result(out)
}

# An int32 result in DuckDB from the BIGINT `e`, an error outside
# +/-(2^31 - 1) as zt_int_result() makes it locally. DuckDB's INTEGER also
# holds -2^31, which R reads as NA_integer_ (#120): casting -e to INTEGER
# refuses e = -2^31, and casting its negation back refuses e = 2^31, so
# `e` is written once, however deep the expression.
zt_sql_int32 <- function(e) {
  sprintf("CAST((- CAST((- (%s)) AS INTEGER)) AS INTEGER)", e)
}

zt_trunc_unit <- function(unit, x, type) {
  if (identical(type$id, "date")) {
    day <- zt_strip(unclass(x))
    ymd <- zt_civil_from_days(day)
    out <- switch(unit,
      year = zt_days_from_civil(ymd$y, 1, 1),
      quarter = zt_days_from_civil(ymd$y, (ymd$m - 1) %/% 3 * 3 + 1, 1),
      month = zt_days_from_civil(ymd$y, ymd$m, 1),
      week = day - (day + 3) %% 7,
      day = day
    )
    return(zt_date_result(out))
  }
  # D63: truncate the local wall clock, then find its instant; no local
  # time is formatted to text and read back (#58).
  tz <- type$tz %||% "UTC"
  secs <- floor(posixct_to_us(x, "timestamp", zt_eval_call()) / 1e6)
  wall <- zt_wall_clock(secs, tz)
  day <- floor(wall / 86400)
  tod <- wall - day * 86400
  ymd <- zt_civil_from_days(day)
  start <- switch(unit,
    year = zt_days_from_civil(ymd$y, 1, 1) * 86400,
    quarter = zt_days_from_civil(ymd$y, (ymd$m - 1) %/% 3 * 3 + 1, 1) * 86400,
    month = zt_days_from_civil(ymd$y, ymd$m, 1) * 86400,
    # 1970-01-01 was a Thursday: Monday is day -3 modulo 7.
    week = (day - (day + 3) %% 7) * 86400,
    day = day * 86400,
    hour = day * 86400 + tod %/% 3600 * 3600,
    minute = day * 86400 + tod %/% 60 * 60,
    second = wall
  )
  out <- zt_wall_to_instant(start, tz, prefer = wall - secs)
  .POSIXct(out, tz)
}

# date_trunc() of a date in DuckDB's date functions, which hold every date
# of D66; its own date_trunc() goes through TIMESTAMP, whose range is
# about 290,000 years. A start before the range is DuckDB's out-of-range
# error, as it is a value error locally; a unit no date has is an error.
zt_sql_date_trunc <- function(unit, d) {
  sprintf(paste(
    "(CASE %1$s WHEN 'day' THEN %2$s",
    "WHEN 'week' THEN %3$s",
    "WHEN 'month' THEN make_date(year(%2$s), month(%2$s), 1)",
    "WHEN 'quarter' THEN make_date(year(%2$s), 3 * quarter(%2$s) - 2, 1)",
    "WHEN 'year' THEN make_date(year(%2$s), 1, 1)",
    "ELSE error(concat('date_trunc() has no unit ', %1$s, ' for date')) END)"
  ), unit, d, zt_sql_date_shift(d, "-", sprintf("(isodow(%s) - 1)", d)))
}

# A date moved by a number of days in DuckDB, counted in BIGINT and
# checked against the range of D66 here, not left to DuckDB's own date
# arithmetic, which let a result of -2^31 days through on the sanitizer
# legs' build.
zt_sql_date_shift <- function(d, op, n) {
  days <- sprintf("(CAST((%s - DATE '1970-01-01') AS BIGINT) %s CAST(%s AS BIGINT))",
                  d, op, n)
  sprintf(paste(
    "(CASE WHEN abs(%1$s) > %2$.0f",
    "THEN error('date overflow: a date is within 2^31 - 2 days of 1970-01-01')",
    "ELSE DATE '1970-01-01' + CAST(%1$s AS INTEGER) END)"
  ), days, zt_date_limit)
}

zt_date_part <- function(part, x, type) {
  tz <- if (identical(type$id, "timestamp")) type$tz %||% "UTC" else "UTC"
  lt <- as.POSIXlt(x, tz = tz)
  out <- switch(part, year = lt$year + 1900L, month = lt$mon + 1L,
                day = lt$mday)
  out <- as.integer(out)
  out[is.na(x)] <- NA_integer_
  out
}

zt_like_regex <- function(p) {
  chars <- strsplit(p, "")[[1L]]
  rx <- vapply(chars, function(ch) {
    if (ch == "%") ".*" else if (ch == "_") "." else
      gsub("([][{}()+*^$|\\\\?.])", "\\\\\\1", ch)
  }, "")
  paste0("^(?s)", paste(rx, collapse = ""), "$")
}

# Aggregate helpers: SQL's null rules (D46). The null elements are dropped;
# over no values the result is the type's missing value.
zt_agg_values <- function(x) x[!zt_is_null(x)]

zt_minmax <- function(x, type, want_max) {
  v <- zt_agg_values(x)
  if (!length(v)) return(na_of(type))
  if (identical(type$id, "string")) {
    s <- sort(unique(v), method = "radix")
    return(if (want_max) s[[length(s)]] else s[[1L]])
  }
  if (identical(type$id, "bool")) {
    return(if (want_max) any(v) else all(v))
  }
  raw <- zt_strip(unclass(v))
  nan <- is.nan(raw)
  if (want_max && any(nan)) {
    out <- NaN
  } else if (!want_max && all(nan)) {
    out <- NaN
  } else {
    r <- raw[!nan]
    out <- if (want_max) max(r) else min(r)
  }
  zt_restore(out, x, type)
}

zt_restore <- function(value, like, type) {
  switch(type$id,
    int32 = as.integer(value),
    date = zt_as_date(value),
    timestamp = structure(as.double(value), class = c("POSIXct", "POSIXt"),
                          tzone = type$tz %||% "UTC"),
    value
  )
}

# upper() and lower() (D45, D67): ASCII letters by their own table, in
# every locale, and only text holding a non-ASCII character through the
# platform's mapping, which then finds no ASCII letter of the other case
# to change. Strings are marked UTF-8 (D58), so chartr() maps characters,
# not bytes, whatever LC_CTYPE is.
zt_case_map <- function(x, upper) {
  # U+FFFE and U+FFFF, noncharacters, have no case, and R refuses to convert
  # them to wide characters, which chartr(), toupper() and tolower() do
  # (#129): a string holding one is mapped piece by piece around them.
  odd <- !is.na(x) & grepl("\\xef\\xbf[\\xbe\\xbf]", x, perl = TRUE, useBytes = TRUE)
  if (any(odd)) {
    out <- x
    out[!odd] <- zt_case_map(x[!odd], upper)
    out[odd] <- vapply(x[odd], zt_case_map_around, "", upper = upper, USE.NAMES = FALSE)
    return(out)
  }
  lower_az <- "abcdefghijklmnopqrstuvwxyz"
  upper_az <- "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
  wide <- !is.na(x) & grepl("[^\001-\177]", x, useBytes = TRUE)
  out <- if (upper) chartr(lower_az, upper_az, x) else chartr(upper_az, lower_az, x)
  if (any(wide)) out[wide] <- enc2utf8(zt_platform_case(out[wide], upper))
  out
}

# One string holding U+FFFE or U+FFFF, mapped in runs of the other
# characters, the noncharacters kept as they are.
zt_case_map_around <- function(s, upper) {
  cp <- utf8ToInt(s)
  keep <- cp == 0xFFFEL | cp == 0xFFFFL
  run <- cumsum(c(TRUE, keep[-1L] != keep[-length(keep)]))
  pieces <- vapply(split(cp, run), intToUtf8, "", USE.NAMES = FALSE)
  map <- !keep[!duplicated(run)]
  pieces[map] <- zt_case_map(pieces[map], upper)
  enc2utf8(paste(pieces, collapse = ""))
}

# trim(): spaces, tabs and line breaks removed at both ends, matched by
# bytes, which is safe because every byte of a multi-byte UTF-8 character is
# above 0x7F; so no string is converted to wide characters (#129). sub()
# leaves the strings it changed unmarked; they are UTF-8 (D58).
zt_trim <- function(x) {
  out <- sub("^[ \t\r\n]+", "", x, perl = TRUE, useBytes = TRUE)
  out <- sub("[ \t\r\n]+$", "", out, perl = TRUE, useBytes = TRUE)
  Encoding(out) <- "UTF-8"
  out
}

# R's toupper() or tolower(): the platform's mapping of a character, which
# for an ASCII letter depends on the locale where the C library's does
# (i to dotted capital I under tr_TR on glibc).
zt_platform_case <- function(x, upper) {
  if (upper) toupper(x) else tolower(x)
}

zt_quote_sql_string <- function(x) paste0("'", gsub("'", "''", x, fixed = TRUE), "'")

# --- the table ------------------------------------------------------------------

zt_vocab_list <- list(
  # arithmetic
  zt_arith_entry("+"),
  zt_arith_entry("-"),
  zt_arith_entry("*"),
  vocab_entry("/", list(sig(c("int32", "int32"), "float64"),
                        sig(c("float64", "float64"), "float64"),
                        sig(c("int32", "float64"), "float64"),
                        sig(c("float64", "int32"), "float64")),
    impl = function(v, t, r, n) {
      a <- as.double(v[[1L]])
      b <- as.double(v[[2L]])
      zt_na_wins(a / b, a, b)
    },
    sql = function(a, t, r) {
      sprintf("(CAST(%s AS DOUBLE) / CAST(%s AS DOUBLE))", a[[1L]], a[[2L]])
    },
    doc = "arithmetic; always float64"),
  vocab_entry("%/%", list(sig(c("int32", "int32"), "int32"),
                          sig(c("float64", "float64"), "float64"),
                          sig(c("int32", "float64"), "float64"),
                          sig(c("float64", "int32"), "float64")),
    impl = function(v, t, r, n) {
      if (r$id == "int32") return(suppressWarnings(v[[1L]] %/% v[[2L]]))
      # floor(x / y), not R's own %/%, which differs for infinite operands
      # (D48).
      a <- as.double(v[[1L]])
      b <- as.double(v[[2L]])
      zt_na_wins(floor(a / b), a, b)
    },
    sql = function(a, t, r) {
      if (r$id == "int32") {
        return(sprintf(paste0("(CASE WHEN %2$s = 0 THEN NULL ELSE CAST(",
                              "floor(CAST(%1$s AS DOUBLE) / CAST(%2$s AS ",
                              "DOUBLE)) AS INTEGER) END)"), a[[1L]], a[[2L]]))
      }
      sprintf("floor(CAST(%s AS DOUBLE) / CAST(%s AS DOUBLE))", a[[1L]], a[[2L]])
    },
    nullable = "always", doc = "floor division; a zero int32 divisor gives NA"),
  vocab_entry("%%", list(sig(c("int32", "int32"), "int32"),
                         sig(c("float64", "float64"), "float64"),
                         sig(c("int32", "float64"), "float64"),
                         sig(c("float64", "int32"), "float64")),
    impl = function(v, t, r, n) {
      if (r$id == "int32") return(suppressWarnings(v[[1L]] %% v[[2L]]))
      # x - y * floor(x / y), not R's own %%, which differs for infinite
      # operands (D48).
      a <- as.double(v[[1L]])
      b <- as.double(v[[2L]])
      zt_na_wins(a - b * floor(a / b), a, b)
    },
    sql = function(a, t, r) {
      if (r$id == "int32") {
        return(sprintf(paste0("(CASE WHEN %2$s = 0 THEN NULL ELSE CAST(",
                              "((CAST(%1$s AS BIGINT) %% %2$s) + %2$s) %% %2$s",
                              " AS INTEGER) END)"), a[[1L]], a[[2L]]))
      }
      sprintf(paste0("(CAST(%1$s AS DOUBLE) - CAST(%2$s AS DOUBLE) * ",
                     "floor(CAST(%1$s AS DOUBLE) / CAST(%2$s AS DOUBLE)))"),
              a[[1L]], a[[2L]])
    },
    nullable = "always", doc = "modulo with the divisor's sign"),
  vocab_entry("^", list(sig(c("int32", "int32"), "float64"),
                        sig(c("float64", "float64"), "float64"),
                        sig(c("int32", "float64"), "float64"),
                        sig(c("float64", "int32"), "float64")),
    impl = function(v, t, r, n) {
      a <- as.double(v[[1L]])
      b <- as.double(v[[2L]])
      out <- a^b
      # NA propagates, unlike R's NA^0 and 1^NA (D46).
      out[zt_is_null(a) | zt_is_null(b)] <- NA_real_
      out
    },
    sql = function(a, t, r) {
      # R's power, which differs from IEEE 754's pow() for a negative base,
      # infinite ones included, with an infinite or fractional exponent
      # (NaN), and for a zero base with a negative exponent (Inf, whatever
      # the zero's sign).
      x <- sprintf("CAST(%s AS DOUBLE)", a[[1L]])
      y <- sprintf("CAST(%s AS DOUBLE)", a[[2L]])
      sprintf(paste0("(CASE WHEN %1$s = 0 AND %2$s < 0 THEN CAST('inf' AS DOUBLE)",
                     " WHEN %1$s < 0 AND (isinf(%2$s) OR %2$s <> floor(%2$s))",
                     " THEN CAST('nan' AS DOUBLE)",
                     " ELSE pow(%1$s, %2$s) END)"), x, y)
    },
    doc = "power, as R's ^; always float64"),
  zt_num1("abs", abs, function(x) sprintf("abs(%s)", x), keep_int = TRUE,
          int_f = abs, int_sql = function(x) sprintf("abs(%s)", x)),
  zt_num1("sqrt", sqrt, function(x) sprintf("sqrt(%s)", x)),
  zt_num1("exp", exp, function(x) sprintf("exp(%s)", x)),
  zt_num1("log", log, function(x) sprintf(
    "(CASE WHEN %1$s < 0 THEN CAST('nan' AS DOUBLE) ELSE ln(%1$s) END)", x),
    doc = "natural logarithm"),
  # rounding
  vocab_entry("round", list(sig("int32", "int32"), sig("float64", "float64"),
                            sig(c("int32", "int32"), "int32"),
                            sig(c("float64", "int32"), "float64")),
    impl = function(v, t, r, n) {
      if (r$id == "int32") {
        return(if (length(v) > 1L) zt_round_int(v[[1L]], v[[2L]]) else v[[1L]])
      }
      d <- if (length(v) > 1L) v[[2L]] else 0L
      if (!length(v[[1L]]) || !length(d)) return(double())
      out <- round(v[[1L]], d)
      out[zt_is_null(d)] <- NA_real_
      out
    },
    sql = function(a, t, r) {
      if (r$id == "int32") {
        if (length(a) == 1L) return(a[[1L]])
        # round_even() of the double is exact for an int32 (zt_round_int()).
        return(zt_sql_int32(sprintf("CAST(round_even(CAST(%s AS DOUBLE), %s) AS BIGINT)",
                                    a[[1L]], a[[2L]])))
      }
      d <- if (length(a) > 1L) a[[2L]] else "0"
      sprintf("round_even(%s, %s)", a[[1L]], d)
    },
    arg_names = c("x", "digits"),
    doc = "rounding half to even, as R"),
  zt_num1("floor", floor, function(x) sprintf("floor(%s)", x), keep_int = TRUE),
  zt_num1("ceiling", ceiling, function(x) sprintf("ceiling(%s)", x),
          keep_int = TRUE),
  # comparison
  zt_cmp_entry("==", "=", zt_equatable),
  zt_cmp_entry("!=", "<>", zt_equatable),
  zt_cmp_entry("<", "<", zt_ordered),
  zt_cmp_entry("<=", "<=", zt_ordered),
  zt_cmp_entry(">", ">", zt_ordered),
  zt_cmp_entry(">=", ">=", zt_ordered),
  vocab_entry("between", list(
    sig(c("T", "T", "T"), "bool", T = zt_ordered),
    sig(c("int32", "float64", "float64"), "bool"),
    sig(c("float64", "int32", "int32"), "bool")),
    impl = function(v, t, r, n) {
      zt_compare(">=", v[[1L]], v[[2L]], t[[1L]], t[[2L]]) &
        zt_compare("<=", v[[1L]], v[[3L]], t[[1L]], t[[3L]])
    },
    sql = function(a, t, r) {
      sprintf("(%s BETWEEN %s AND %s)", a[[1L]], a[[2L]], a[[3L]])
    },
    doc = "lo <= x <= hi"),
  # logic
  vocab_entry("&", list(sig(c("bool", "bool"), "bool")),
    impl = function(v, t, r, n) v[[1L]] & v[[2L]],
    sql = function(a, t, r) sprintf("(%s AND %s)", a[[1L]], a[[2L]]),
    nullable = "propagate", doc = "three-valued and"),
  vocab_entry("|", list(sig(c("bool", "bool"), "bool")),
    impl = function(v, t, r, n) v[[1L]] | v[[2L]],
    sql = function(a, t, r) sprintf("(%s OR %s)", a[[1L]], a[[2L]]),
    doc = "three-valued or"),
  vocab_entry("!", list(sig("bool", "bool")),
    impl = function(v, t, r, n) !v[[1L]],
    sql = function(a, t, r) sprintf("(NOT %s)", a[[1L]]),
    doc = "not"),
  vocab_entry("is.na", lapply(zt_value_types, function(id) sig(id, "bool")),
    impl = function(v, t, r, n) zt_is_null(v[[1L]]),
    sql = function(a, t, r) sprintf("(%s IS NULL)", a[[1L]]),
    nullable = "never", synonyms = "is_null",
    doc = "missing; NaN is a value, not missing"),
  vocab_entry("coalesce", list(sig("T", "T", variadic = TRUE, T = zt_value_types)),
    impl = function(v, t, r, n) {
      out <- zt_recycle_n(v[[1L]], n)
      for (x in v[-1L]) {
        miss <- which(zt_is_null(out))
        if (!length(miss)) break
        x <- zt_recycle_n(x, n)
        out <- zt_assign(out, miss, zt_take(x, miss))
      }
      out
    },
    sql = function(a, t, r) sprintf("coalesce(%s)", paste(a, collapse = ", ")),
    nullable = "all", doc = "the first value that is not missing"),
  vocab_entry("ifelse", list(sig(c("bool", "T", "T"), "T", T = zt_value_types)),
    impl = function(v, t, r, n) {
      cond <- rep_len(v[[1L]], n)
      yes <- zt_recycle_n(v[[2L]], n)
      out <- zt_recycle_n(v[[3L]], n)
      take <- which(cond %in% TRUE)
      out <- zt_assign(out, take, zt_take(yes, take))
      zt_assign(out, which(is.na(cond)), na_of(r))
    },
    sql = function(a, t, r) sprintf(
      "(CASE WHEN %1$s IS NULL THEN NULL WHEN %1$s THEN %2$s ELSE %3$s END)",
      a[[1L]], a[[2L]], a[[3L]]),
    nullable = "always", arg_names = c("test", "yes", "no"),
    doc = "an NA condition gives NA, as in R"),
  # strings
  vocab_entry("nchar", list(sig("string", "int32")),
    impl = function(v, t, r, n) nchar(v[[1L]], type = "chars"),
    sql = function(a, t, r) sprintf("CAST(length(%s) AS INTEGER)", a[[1L]]),
    synonyms = "length", doc = "number of characters"),
  vocab_entry("upper", list(sig("string", "string")),
    impl = function(v, t, r, n) zt_case_map(v[[1L]], upper = TRUE),
    sql = function(a, t, r) sprintf("upper(%s)", a[[1L]]),
    synonyms = "toupper",
    doc = "ASCII letters alike in every locale; other letters as the platform maps them"),
  vocab_entry("lower", list(sig("string", "string")),
    impl = function(v, t, r, n) zt_case_map(v[[1L]], upper = FALSE),
    sql = function(a, t, r) sprintf("lower(%s)", a[[1L]]),
    synonyms = "tolower",
    doc = "ASCII letters alike in every locale; other letters as the platform maps them"),
  vocab_entry("substr", list(sig(c("string", "int32", "int32"), "string")),
    impl = function(v, t, r, n) substr(v[[1L]], v[[2L]], v[[3L]]),
    sql = function(a, t, r) sprintf(paste0(
      "(CASE WHEN %1$s IS NULL OR %2$s IS NULL OR %3$s IS NULL THEN NULL ",
      "WHEN %3$s < greatest(%2$s, 1) THEN '' ELSE substring(%1$s, ",
      "greatest(%2$s, 1), %3$s - greatest(%2$s, 1) + 1) END)"),
      a[[1L]], a[[2L]], a[[3L]]),
    arg_names = c("x", "start", "stop"),
    doc = "characters start to stop, as R's substr()"),
  vocab_entry("concat", list(sig("string", "string", variadic = TRUE)),
    impl = function(v, t, r, n) {
      out <- do.call(paste0, v)
      if (!length(out) || any(lengths(v) == 0L)) return(character())
      miss <- Reduce(`|`, lapply(v, function(x) rep_len(is.na(x), length(out))))
      out[miss] <- NA_character_
      out
    },
    sql = function(a, t, r) sprintf("(%s)", paste(a, collapse = " || ")),
    synonyms = "paste0", doc = "joins strings; NA if any is NA"),
  vocab_entry("trim", list(sig("string", "string")),
    impl = function(v, t, r, n) zt_trim(v[[1L]]),
    sql = function(a, t, r) sprintf(
      "trim(%s, ' ' || chr(9) || chr(13) || chr(10))", a[[1L]]),
    synonyms = "trimws", doc = "removes spaces, tabs and line breaks at both ends"),
  # patterns
  vocab_entry("like", list(sig(c("string", "string"), "bool")),
    impl = function(v, t, r, n) {
      p <- v[[2L]]
      x <- v[[1L]]
      m <- max(length(x), length(p))
      if (!length(x) || !length(p)) return(logical())
      x <- rep_len(x, m)
      p <- rep_len(p, m)
      out <- rep(NA, m)
      for (pat in unique(p[!is.na(p)])) {
        k <- which(p %in% pat & !is.na(x))
        out[k] <- grepl(zt_like_regex(pat), x[k], perl = TRUE)
      }
      out
    },
    sql = function(a, t, r) sprintf("(%s LIKE %s)", a[[1L]], a[[2L]]),
    doc = "SQL LIKE: % any run, _ one character"),
  vocab_entry("starts_with", list(sig(c("string", "string"), "bool")),
    impl = function(v, t, r, n) startsWith(v[[1L]], v[[2L]]),
    sql = function(a, t, r) sprintf("starts_with(%s, %s)", a[[1L]], a[[2L]]),
    synonyms = "startsWith"),
  # dates
  vocab_entry("year", list(sig("date", "int32"), sig("timestamp", "int32")),
    impl = function(v, t, r, n) zt_date_part("year", v[[1L]], t[[1L]]),
    sql = function(a, t, r) sprintf("CAST(year(%s) AS INTEGER)", a[[1L]])),
  vocab_entry("month", list(sig("date", "int32"), sig("timestamp", "int32")),
    impl = function(v, t, r, n) zt_date_part("month", v[[1L]], t[[1L]]),
    sql = function(a, t, r) sprintf("CAST(month(%s) AS INTEGER)", a[[1L]])),
  vocab_entry("day", list(sig("date", "int32"), sig("timestamp", "int32")),
    impl = function(v, t, r, n) zt_date_part("day", v[[1L]], t[[1L]]),
    sql = function(a, t, r) sprintf("CAST(day(%s) AS INTEGER)", a[[1L]])),
  vocab_entry("date_trunc", list(
    sig(c("string", "date"), "arg2",
        check = function(t) TRUE),
    sig(c("string", "timestamp"), "arg2")),
    impl = function(v, t, r, n) {
      unit <- v[[1L]]
      if (length(unit) != 1L || !unit %in% c("year", "quarter", "month",
                                             "week", "day", "hour", "minute",
                                             "second") ||
          identical(t[[2L]]$id, "date") && unit %in% c("hour", "minute", "second")) {
        zutable_abort("value", sprintf("date_trunc() has no unit \"%s\" for %s",
                                       unit, format(t[[2L]])), call = zt_eval_call())
      }
      zt_trunc_unit(unit, v[[2L]], t[[2L]])
    },
    sql = function(a, t, r) {
      if (identical(r$id, "date")) return(zt_sql_date_trunc(a[[1L]], a[[2L]]))
      sprintf("date_trunc(%s, %s)", a[[1L]], a[[2L]])
    },
    arg_names = c("unit", "x"),
    doc = "the start of the year, quarter, month, week (Monday), day, hour, minute or second"),
  # aggregates (SQL's null rules, D46)
  vocab_entry("count", list(sig(character(), "int32"),
                            lapply(zt_value_types, function(id) sig(id, "int32"))[[1L]]),
    impl = function(v, t, r, n) {
      if (!length(v)) return(as.integer(n))
      as.integer(sum(!zt_is_null(v[[1L]])))
    },
    sql = function(a, t, r) {
      if (!length(a)) return("CAST(count(*) AS INTEGER)")
      sprintf("CAST(count(%s) AS INTEGER)", a[[1L]])
    },
    kind = "aggregate", nullable = "never", masking = TRUE,
    doc = "rows, or values that are not missing"),
  vocab_entry("count_distinct", lapply(zt_equatable, function(id) sig(id, "int32")),
    impl = function(v, t, r, n) {
      as.integer(length(unique(zt_agg_values(v[[1L]]))))
    },
    sql = function(a, t, r) sprintf("CAST(count(DISTINCT %s) AS INTEGER)", a[[1L]]),
    kind = "aggregate", nullable = "never", masking = TRUE,
    synonyms = "n_distinct", doc = "distinct values that are not missing"),
  vocab_entry("sum", list(sig("int32", "float64"), sig("float64", "float64")),
    impl = function(v, t, r, n) {
      x <- zt_agg_values(as.double(v[[1L]]))
      if (!length(x)) NA_real_ else sum(x)
    },
    sql = function(a, t, r) sprintf("sum(CAST(%s AS DOUBLE))", a[[1L]]),
    kind = "aggregate", nullable = "always", doc = "always float64"),
  vocab_entry("mean", list(sig("int32", "float64"), sig("float64", "float64")),
    impl = function(v, t, r, n) {
      x <- zt_agg_values(as.double(v[[1L]]))
      if (!length(x)) NA_real_ else mean(x)
    },
    sql = function(a, t, r) sprintf("avg(CAST(%s AS DOUBLE))", a[[1L]]),
    kind = "aggregate", nullable = "always", synonyms = "avg"),
  vocab_entry("min", lapply(zt_ordered, function(id) sig(id, "arg1")),
    impl = function(v, t, r, n) zt_minmax(v[[1L]], t[[1L]], FALSE),
    sql = function(a, t, r) {
      sprintf("min(%s)", a[[1L]])
    },
    kind = "aggregate", nullable = "always"),
  vocab_entry("max", lapply(zt_ordered, function(id) sig(id, "arg1")),
    impl = function(v, t, r, n) zt_minmax(v[[1L]], t[[1L]], TRUE),
    sql = function(a, t, r) {
      sprintf("max(%s)", a[[1L]])
    },
    kind = "aggregate", nullable = "always"),
  vocab_entry("first", list(sig("T", "T", T = zt_value_types)),
    impl = function(v, t, r, n) {
      x <- v[[1L]]
      if (!zt_nrow_of(x)) na_of(r) else zt_take(x, 1L)
    },
    sql = function(a, t, r) sprintf("first(%s ORDER BY \".zt_row\")", a[[1L]]),
    kind = "aggregate", nullable = "always", doc = "the first value, missing or not"),
  vocab_entry("last", list(sig("T", "T", T = zt_value_types)),
    impl = function(v, t, r, n) {
      x <- v[[1L]]
      k <- zt_nrow_of(x)
      if (!k) na_of(r) else zt_take(x, k)
    },
    sql = function(a, t, r) sprintf("last(%s ORDER BY \".zt_row\")", a[[1L]]),
    kind = "aggregate", nullable = "always", doc = "the last value, missing or not"),
  vocab_entry("any", list(sig("bool", "bool")),
    impl = function(v, t, r, n) {
      x <- zt_agg_values(v[[1L]])
      if (!length(x)) NA else any(x)
    },
    sql = function(a, t, r) sprintf("bool_or(%s)", a[[1L]]),
    kind = "aggregate", nullable = "always"),
  vocab_entry("all", list(sig("bool", "bool")),
    impl = function(v, t, r, n) {
      x <- zt_agg_values(v[[1L]])
      if (!length(x)) NA else all(x)
    },
    sql = function(a, t, r) sprintf("bool_and(%s)", a[[1L]]),
    kind = "aggregate", nullable = "always")
)

# count's second signature: one argument of any value type.
zt_vocab_list[[which(vapply(zt_vocab_list, function(e) e$name, "") == "count")]]$sigs <-
  c(list(sig(character(), "int32")),
    lapply(zt_value_types, function(id) sig(id, "int32")))

# The special forms (case, cast, %in%, r) are typed by hand in R/expr.R and
# R/cast.R; their entries carry the rest of the row.
zt_vocab_list <- c(zt_vocab_list, list(
  vocab_entry("%in%", list(),
    impl = function(v, t, r, n) {
      x <- v[[1L]]
      out <- if (identical(t[[1L]]$id, "string")) x %in% v[[2L]] else
        zt_strip(unclass(x)) %in% zt_strip(unclass(v[[2L]]))
      out[zt_is_null(x)] <- NA
      out
    },
    sql = function(a, t, r) sprintf("(%s IN %s)", a[[1L]], a[[2L]]),
    doc = "membership in a set of constants; NA for a missing value"),
  vocab_entry("case", list(),
    impl = NULL, sql = NULL, nullable = "always",
    doc = "`condition ~ value` pairs and `.default`; an NA condition is skipped"),
  vocab_entry("cast", list(), impl = NULL, sql = NULL,
    doc = "conversion that errors on the first value it cannot represent")
))

names(zt_vocab_list) <- vapply(zt_vocab_list, function(e) e$name, "")
zt_vocab <- zt_vocab_list

zt_vocab_synonyms <- local({
  out <- character()
  for (e in zt_vocab) {
    for (s in e$synonyms) out[[s]] <- e$name
  }
  out
})

# Every name of an aggregate, synonyms included: never folded (#126).
zt_aggregate_names <- local({
  agg <- Filter(function(e) identical(e$kind, "aggregate"), zt_vocab)
  unname(c(names(agg), unlist(lapply(agg, function(e) e$synonyms))))
})

zt_vocab_lookup <- function(fn) {
  if (!is.null(zt_vocab[[fn]]) && length(zt_vocab[[fn]]$sigs)) {
    return(zt_vocab[[fn]])
  }
  canon <- zt_vocab_synonyms[fn]
  if (!is.na(canon)) return(zt_vocab[[canon]])
  NULL
}
