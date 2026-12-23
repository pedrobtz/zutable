# Local semantics against base R, where they are the vocabulary's own and
# not simply R's defaults: the overflow rule, NaN as a value, byte order,
# SQL's null rules for aggregates, and NA propagation.

test_that("int32 arithmetic is straddled at the overflow limit", {
  big <- .Machine$integer.max
  expect_identical(ev(quote(a + b), a = big - 1L, b = 1L), big)
  expect_error(ev(quote(a + b), a = big, b = 1L), class = "zutable_value_error")
  expect_error(ev(quote(a + b), a = big, b = 2L), class = "zutable_value_error")
  expect_identical(ev(quote(a - b), a = -big + 1L, b = 1L), -big)
  expect_error(ev(quote(a - b), a = -big, b = 1L), class = "zutable_value_error")
  expect_error(ev(quote(a * b), a = 46341L, b = 46341L), class = "zutable_value_error")
  expect_identical(ev(quote(a * b), a = 46340L, b = 46340L), 46340L * 46340L)
  expect_identical(ev(quote(-a), a = big), -big)
  expect_identical(ev(quote(d - e), d = as.Date("2026-01-02"),
                      e = as.Date("2026-01-01")), 1L)
})

test_that("NaN is a value: equal to itself, above every number (D47)", {
  x <- c(NaN, NaN, 1, Inf, NA)
  y <- c(NaN, 1, NaN, NaN, 1)
  expect_identical(ev(quote(a == b), a = x, b = y), c(TRUE, FALSE, FALSE, FALSE, NA))
  expect_identical(ev(quote(a > b), a = x, b = y), c(FALSE, TRUE, FALSE, FALSE, NA))
  expect_identical(ev(quote(is.na(a)), a = x), c(FALSE, FALSE, FALSE, FALSE, TRUE))
  expect_identical(ev(quote(max(a)), a = c(1, NaN)), NaN)
  expect_identical(ev(quote(min(a)), a = c(1, NaN)), 1)
  expect_identical(ev(quote(count(a)), a = x), 4L)
  expect_true(is.nan(ev(quote(sum(a)), a = c(1, NaN, NA))))
})

test_that("NA wins over NaN in arithmetic", {
  expect_identical(ev(quote(a * b), a = c(NA, NaN), b = c(NaN, NA)), c(NA_real_, NA_real_))
  expect_identical(ev(quote(a ^ b), a = c(NA, 1), b = c(0, NA)), c(NA_real_, NA_real_))
})

test_that("strings compare by bytes under a collation that does not", {
  # testthat runs tests under LC_COLLATE=C, where base R compares bytes too;
  # a real collation shows the difference.
  ok <- suppressWarnings(Sys.setlocale("LC_COLLATE", "en_US.UTF-8"))
  skip_if(!nzchar(ok), "no en_US.UTF-8 locale")
  withr::defer(Sys.setlocale("LC_COLLATE", "C"))
  skip_if(!("a" < "B"), "the locale's collation is byte order")
  expect_identical(ev(quote(a < b), a = "a", b = "B"), FALSE)
  expect_identical(ev(quote(max(a)), a = c("a", "B")), "a")
  expect_identical(ev(quote(min(a)), a = c("a", "B")), "B")
})

test_that("upper() and lower() map ASCII under tr_TR.UTF-8 as anywhere (D67, #130)", {
  # Turkish maps i to dotted capital I in the C library's tables (glibc).
  local_ctype("tr_TR.UTF-8")
  check_case_mapping("tr_TR.UTF-8")
})

test_that("upper() and lower() map ASCII under a hostile LC_CTYPE (D67, #130)", {
  local_ctype("C")
  check_case_mapping("C")
})

test_that("upper() and lower() map ASCII under a single-byte Turkish LC_CTYPE (D67, #130)", {
  old <- Sys.getlocale("LC_CTYPE")
  avail <- Filter(function(l) nzchar(suppressWarnings(Sys.setlocale("LC_CTYPE", l))),
                  c("tr_TR.ISO8859-9", "tr_TR.ISO-8859-9", "tr_TR.iso88599"))
  Sys.setlocale("LC_CTYPE", old)
  skip_if(!length(avail), "the system has no single-byte tr_TR locale")
  local_ctype(avail[[1L]])
  check_case_mapping(avail[[1L]])
})

test_that("ASCII never reaches the platform's case mapping (D67, #130)", {
  # glibc's tables under tr_TR: i to dotted capital I, I to dotless i.
  # macOS's R maps neither, so the tests above pass there either way; this
  # platform is the one they guard against.
  turkish <- function(x, upper) {
    if (upper) toupper(chartr("i", "\u0130", x)) else tolower(chartr("I", "\u0131", x))
  }
  local_mocked_bindings(zt_platform_case = turkish)
  check_case_mapping("a Turkish platform mapping")
})

test_that("strings compare by bytes, whatever the collation", {
  a <- c("B", "a", "Z", "é", "e")
  b <- c("a", "B", "a", "f", "é")
  want <- vapply(seq_along(a), function(i) {
    x <- as.integer(charToRaw(enc2utf8(a[[i]])))
    y <- as.integer(charToRaw(enc2utf8(b[[i]])))
    k <- min(length(x), length(y))
    d <- which(x[seq_len(k)] != y[seq_len(k)])
    if (length(d)) x[[d[[1L]]]] < y[[d[[1L]]]] else length(x) < length(y)
  }, NA)
  expect_identical(ev(quote(a < b), a = a, b = b), want)
  expect_identical(ev(quote(max(a)), a = a), "é")
  expect_identical(ev(quote(min(a)), a = a), "B")
})

test_that("aggregates follow SQL's null rules (D46)", {
  expect_identical(ev(quote(sum(a)), a = c(1L, NA, 2L)), 3)
  expect_identical(ev(quote(sum(a)), a = c(NA_integer_, NA)), NA_real_)
  expect_identical(ev(quote(sum(a)), a = integer()), NA_real_)
  expect_identical(ev(quote(mean(a)), a = c(1, NA, 4)), 2.5)
  expect_identical(ev(quote(count()), a = c(1, NA)), 2L)
  expect_identical(ev(quote(count(a)), a = c(1, NA)), 1L)
  expect_identical(ev(quote(count_distinct(a)), a = c("x", "y", "x", NA)), 2L)
  expect_identical(ev(quote(any(a)), a = c(NA, FALSE)), FALSE)
  expect_identical(ev(quote(all(a)), a = logical()), NA)
  expect_identical(ev(quote(first(a)), a = c(NA, 2L)), NA_integer_)
  expect_identical(ev(quote(last(a)), a = c(1L, 2L)), 2L)
  expect_identical(ev(quote(min(a)), a = as.Date(c("2026-02-01", NA, "2026-01-01"))),
                   as.Date("2026-01-01"))
})

test_that("R's own behaviour where the vocabulary keeps it", {
  expect_identical(ev(quote(a %/% b), a = c(7L, -7L, 7L), b = c(2L, 2L, 0L)),
                   c(3L, -4L, NA))
  expect_identical(ev(quote(a %% b), a = c(7L, -7L), b = c(-2L, 2L)), c(-1L, 1L))
  expect_identical(ev(quote(substr(a, 2L, 3L)), a = c("abcd", "a", NA)),
                   substr(c("abcd", "a", NA), 2L, 3L))
  expect_identical(ev(quote(round(a)), a = c(0.5, 1.5, 2.5, -0.5)),
                   round(c(0.5, 1.5, 2.5, -0.5)))
  expect_identical(ev(quote(ifelse(c, 1L, 2L)), c = c(TRUE, NA, FALSE)), c(1L, NA, 2L))
  expect_identical(ev(quote(a ^ b), a = c(-1, 0, -8), b = c(Inf, -1, 1/3)),
                   c(-1, 0, -8)^c(Inf, -1, 1/3))
  expect_identical(ev(quote(nchar(a)), a = c("café", "", NA)), c(4L, 0L, NA))
  expect_identical(ev(quote(trim(a)), a = c(" \tx \n", "y")), c("x", "y"))
})

test_that("D48: float %/% and %% are floor(x / y) and x - y * floor(x / y)", {
  x <- c(-3, 5, 7.5, 1)
  y <- c(Inf, Inf, 2, 0)
  expect_identical(ev(quote(a %/% b), a = x, b = y), floor(x / y))
  expect_identical(ev(quote(a %% b), a = x, b = y), x - y * floor(x / y))
})

test_that("NA propagates through concat, like and %in%", {
  expect_identical(ev(quote(paste0(a, b)), a = c("x", NA), b = c("y", "z")),
                   c("xy", NA))
  expect_identical(ev(quote(like(a, "a%")), a = c("ab", "ba", NA)), c(TRUE, FALSE, NA))
  expect_identical(ev(quote(like(a, "a_c")), a = c("abc", "a.c", "ac", "a\nc")),
                   c(TRUE, TRUE, FALSE, TRUE))
  expect_identical(ev(quote(like(a, "50%")), a = c("50%", "500", "5")),
                   c(TRUE, TRUE, FALSE))
  expect_identical(ev(quote(a %in% c(1L, 3L)), a = c(1L, 2L, NA)), c(TRUE, FALSE, NA))
  expect_error(ev(quote(a %in% c(1L, NA)), a = 1:2), class = "zutable_value_error")
})

test_that("case() takes the first TRUE condition; NA conditions are skipped", {
  out <- ev(quote(case(a > 2 ~ "big", a > 0 ~ "small", .default = "none")),
            a = c(3L, 1L, NA, -1L))
  expect_identical(out, c("big", "small", "none", "none"))
  expect_identical(ev(quote(case(a > 2 ~ a)), a = c(3L, 1L)), c(3L, NA))
  expect_error(ev(quote(case(a ~ 1L)), a = 1:2), class = "zutable_type_error")
  expect_error(ev(quote(case(a > 1 ~ 1L, .default = "x")), a = 1:2),
               class = "zutable_type_error")
})

test_that("dates: parts and date_trunc", {
  d <- as.Date(c("2026-03-15", "2025-12-31", NA))
  expect_identical(ev(quote(year(a)), a = d), c(2026L, 2025L, NA))
  expect_identical(ev(quote(month(a)), a = d), c(3L, 12L, NA))
  expect_identical(ev(quote(date_trunc("month", a)), a = d),
                   as.Date(c("2026-03-01", "2025-12-01", NA)))
  expect_identical(ev(quote(date_trunc("week", a)), a = as.Date("2026-11-19")),
                   as.Date("2026-11-16"))
  expect_error(ev(quote(date_trunc("hour", a)), a = d), class = "zutable_value_error")
  t <- as.POSIXct("2026-03-15 13:45:10", tz = "Asia/Tokyo")
  expect_identical(ev(quote(day(a)), a = t), 15L)
  expect_identical(format(ev(quote(date_trunc("hour", a)), a = t), tz = "Asia/Tokyo"),
                   "2026-03-15 13:00:00")
})

test_that("r() runs arbitrary R and checks its declared type", {
  s <- schema(px = float64, qty = int32)
  cols <- list(px = c(1, 2), qty = c(3L, 4L))
  my_model <- function(a, b) a * b
  node <- zt_translate(quote(r(my_model(px, qty), float64)), s, environment())
  expect_true(node$opaque)
  expect_setequal(node$columns, c("px", "qty"))
  expect_identical(zt_eval(node, cols, 2L), c(3, 8))
  bad <- zt_translate(quote(r(as.character(px), float64)), s, environment())
  expect_error(zt_eval(bad, cols, 2L), class = "zutable_type_error")
  short <- zt_translate(quote(r(px[1:3], float64)), s, environment())
  expect_error(zt_eval(short, cols, 2L), class = "zutable_type_error")
  expect_error(zt_sql_expr(node), class = "zutable_engine_error")
})

test_that("SQL literals do not change under a hostile session", {
  s <- schema(f = float64, i = int32)
  node <- zt_translate(quote(f * 0.1 + i + 12345678.9), s, environment())
  plain_sql <- zt_sql_expr(node)
  withr::local_options(OutDec = ",", scipen = -5, digits = 3)
  expect_identical(zt_sql_expr(node), plain_sql)
  expect_match(plain_sql, "CAST(12345678.9 AS DOUBLE)", fixed = TRUE)
  expect_match(plain_sql, "CAST(0.10000000000000001 AS DOUBLE)", fixed = TRUE)
})

test_that("a float64 literal is C's %.17g of the double, on every platform (#137)", {
  # The doubles are built from their bits, not read from R's literals, and
  # the texts are Python's "%.17g" of the same bits. R's own sprintf() gives
  # "0.1" and "9007199254740992" for the first two on Windows arm64.
  bits <- function(hex) {
    readBin(as.raw(strtoi(substring(hex, seq(15, 1, -2), seq(16, 2, -2)), 16L)),
            "double", n = 1L, size = 8L, endian = "little")
  }
  x <- c(
    bits("433fffffffffffff"), # 2^53 - 1
    bits("3fb999999999999a"), # 0.1
    bits("0000000000000001"), # 2^-1074, the least subnormal
    bits("000fffffffffffff"), # the greatest subnormal
    bits("43300c671b1fffff") # 4517236603617279, above 2^52
  )
  want <- c(
    "9007199254740991", "0.10000000000000001", "4.9406564584124654e-324",
    "2.2250738585072009e-308", "4517236603617279"
  )
  float64 <- zt_type("float64")
  got <- vapply(x, function(v) zt_sql_literal(v, float64), "")
  expect_identical(got, sprintf("CAST(%s AS DOUBLE)", want))
  expect_identical(zt_sql_ts_in_range("t"), "abs(epoch_us(t)) < 8589934592000000")
  # DuckDB reads each literal back as the same double.
  skip_if_not_installed("duckdb")
  skip_if_not_installed("DBI")
  con <- duck_connect()
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  back <- vapply(got, function(l) DBI::dbGetQuery(con, paste("SELECT", l, "AS v"))$v, 0)
  expect_identical(unname(back), x)
})

test_that("date_trunc() in a zone follows the wall clock across DST (#58)", {
  # Nothing depends on the session's zone.
  withr::local_timezone("Pacific/Chatham")
  # Under gctorture, every case at three units through the kernel: the
  # calendar arithmetic is pure R and the same in both executors.
  units <- if (under_torture()) c("hour", "day", "week") else NULL
  executors <- if (under_torture()) "kernel" else c("kernel", "reference")
  for (case in dst_cases()) {
    z <- as_zutable(data.frame(t = .POSIXct(utc(case$at), case$tz)))
    for (unit in units %||% names(case$want)) {
      for (ex in executors) {
        withr::local_options(zutable.executor = ex)
        got <- z[select = .(r = date_trunc(..unit, t))]$r
        expect_identical(as.double(got), utc(case$want[[unit]]),
                         info = paste(case$tz, case$at, unit, ex))
        expect_identical(attr(got, "tzone"), case$tz)
      }
    }
  }
})

test_that("a date casts to a zoned timestamp at its first local instant (#58)", {
  withr::local_timezone("Pacific/Chatham")
  cases <- list(
    c("America/Sao_Paulo", "2018-11-04", "2018-11-04 03:00:00"),
    c("America/Sao_Paulo", "2019-02-16", "2019-02-16 02:00:00"),
    c("America/New_York", "2018-11-04", "2018-11-04 04:00:00"),
    c("America/New_York", "2018-03-11", "2018-03-11 05:00:00"),
    c("Europe/London", "2018-03-25", "2018-03-25 00:00:00"),
    c("Australia/Lord_Howe", "2018-10-07", "2018-10-06 13:30:00"),
    c("UTC", "1969-12-31", "1969-12-31 00:00:00")
  )
  for (k in cases) {
    got <- ec(as.Date(k[[2L]]), call("timestamp", "us", k[[1L]]))
    expect_identical(as.double(got), utc(k[[3L]]), info = paste(k, collapse = " "))
    expect_identical(attr(got, "tzone"), k[[1L]])
  }
  expect_identical(as.double(ec(as.Date(c("2018-11-04", NA)),
                                quote(timestamp("us", "America/Sao_Paulo")))),
                   c(utc("2018-11-04 03:00:00"), NA))
  # And back: the local calendar day of an instant.
  at <- .POSIXct(c(utc("2018-11-04 02:59:59"), utc("2018-11-04 03:00:00"), -0.5),
                 "America/Sao_Paulo")
  expect_identical(ec(at, quote(date)),
                   as.Date(c("2018-11-03", "2018-11-04", "1969-12-31")))
})

test_that("a date outside years 0 to 9999 casts to ISO 8601 expanded text (#58)", {
  # 0001-01-01 is day -719162; year 0 is a leap year and -1 is not.
  d <- structure(c(-719162, -719162 - 366, -719162 - 366 - 365,
                   as.double(as.Date("9999-12-31")) + 1, NA), class = "Date")
  want <- c("0001-01-01", "0000-01-01", "-000001-01-01", "+010000-01-01", NA)
  expect_identical(ec(d, quote(string)), want)
  z <- zutable(d = d)
  lit <- d[[3L]]
  out <- utils::capture.output(explain(z[d == lit]))
  expect_true(any(grepl('date "-000001-01-01"', out, fixed = TRUE)))
  expect_identical(zt_sql_literal(d[[3L]], zt_type("date")),
                   "(DATE '1970-01-01' + CAST(-719893 AS INTEGER))")
  # date_trunc() of such a date: 0000-03-01 to its year, quarter and month.
  mar <- structure(-719528 + 31 + 29 + 14, class = "Date")
  expect_identical(unclass(ev(quote(date_trunc("year", d)), d = mar)), -719528)
  expect_identical(unclass(ev(quote(date_trunc("quarter", d)), d = mar)), -719528)
  expect_identical(unclass(ev(quote(date_trunc("month", d)), d = mar)), -719528 + 31 + 29)
})

test_that("date_trunc() in a zone agrees with DuckDB's ICU (#58)", {
  skip_conformance_under_torture()
  con <- duck_connect_icu()
  later <- 0L
  for (case in dst_cases()) {
    DBI::dbExecute(con, sprintf("SET TimeZone = '%s'", case$tz))
    for (unit in names(case$want)) {
      z <- as_zutable(data.frame(t = .POSIXct(utc(case$at), case$tz)))
      got <- z[select = .(r = date_trunc(..unit, t))]$r
      sql <- sprintf(paste("SELECT epoch_us(date_trunc('%s',",
                           "to_timestamp(CAST(%.6f AS DOUBLE)))) AS r"),
                     unit, utc(case$at))
      want <- DBI::dbGetQuery(con, sql)$r
      info <- paste(case$tz, case$at, unit)
      later <- later + sum(expect_trunc_matches_icu(posixct_to_us(got), as.double(want),
                                                    utc(case$at) * 1e6, case$tz, info))
      # And where ICU answers later than the input, D63's answer is the
      # one written by hand.
      expect_identical(as.double(got), utc(case$want[[unit]]), info = info)
    }
  }
  # The three fall-back hours of dst_cases(), truncated to the hour, are
  # where the two rules part (DuckDB 2.0.1).
  expect_identical(later, 3L)
})

test_that("abs() of an int32 is its absolute value; floor() and ceiling() keep it (#117)", {
  x <- c(-.Machine$integer.max, -7L, -1L, 0L, 3L, .Machine$integer.max, NA)
  for (ex in c("kernel", "reference")) {
    r <- with_executor(ex, zutable(i = x)[select = .(a = abs(i), f = floor(i), c = ceiling(i))])
    # Base R is the oracle; the int32 range is symmetric, so abs() cannot overflow.
    expect_identical(r$a, abs(x), info = ex)
    expect_identical(r$f, as.integer(floor(as.double(x))), info = ex)
    expect_identical(r$c, as.integer(ceiling(as.double(x))), info = ex)
    for (nm in c("a", "f", "c")) {
      expect_identical(schema(r)$fields[[nm]]$type$id, "int32", info = paste(ex, nm))
    }
  }
})

test_that("round(x, digits) of an int32 rounds to 10^-digits, half to even (#118)", {
  imax <- .Machine$integer.max
  x <- c(-imax, -imax + 2L, -1500000000L, -250L, -25L, -15L, -5L, -1L, 0L, 1L, 4L,
         5L, 6L, 14L, 15L, 25L, 35L, 250000L, 1234567L, 1500000000L, 2147483640L, 2147483644L,
         imax, NA)
  d <- c(-imax, -400L, -11L, -10L, -9L, -5L, -3L, -2L, -1L, 0L, 1L, 5L, imax, NA)
  grid <- expand.grid(x = x, d = d)
  # Two oracles. Off a tie, base R's round() of the same numbers. At a tie
  # R's round() is not half to even for a negative digits: it scales by an
  # inexact power of ten, so round(2.5e5, -5) is 3e5 and round(2.5e9, -9)
  # 3e9. There the oracle is R's half-to-even round() of x / 10^-digits,
  # which is exact (x is whole and below 2^31, so the quotient is the tie
  # itself or nearer to its own integer than to the tie). Below digits =
  # -10 every int32 is nearer 0 than 10^10. A missing digits gives a
  # missing result (D46).
  xd <- as.double(grid$x)
  dd <- as.double(grid$d)
  step <- 10^pmin(-dd, 10)
  want <- ifelse(dd >= 0, xd, round(xd / step) * step)
  want[is.na(dd)] <- NA
  tie <- !is.na(xd) & !is.na(dd) & dd < 0 & xd %% step == step / 2
  expect_true(any(tie))
  base <- round(xd, dd)
  base[is.na(dd)] <- NA
  expect_identical(round(base[!tie]), want[!tie])
  expect_identical(round(round(c(2.5e5, 2.5e9), c(-5, -9))), c(3e5, 3e9))
  inside <- is.na(want) | abs(want) <= imax
  expect_identical(round(c(15, 25, 5, -25, 2.5e5, 2.5e9, 3.5e9) / c(10, 10, 10, 10, 1e5, 1e9, 1e9)),
                   c(2, 2, 0, -2, 2, 2, 4))
  for (ex in c("kernel", "reference")) {
    z <- zutable(x = grid$x[inside], d = grid$d[inside])
    r <- with_executor(ex, z[select = .(r = round(x, d), one = round(x))])
    expect_identical(r$r, as.integer(want[inside]), info = ex)
    expect_identical(r$one, grid$x[inside], info = ex)
    expect_identical(schema(r)$fields$r$type$id, "int32", info = ex)
    # A result past +/-(2^31 - 1) is the usual overflow error.
    for (k in which(!inside)) {
      z1 <- zutable(x = grid$x[[k]], d = grid$d[[k]])
      expect_error(with_executor(ex, z1[select = .(r = round(x, d))]),
                   class = "zutable_value_error",
                   info = paste(ex, grid$x[[k]], grid$d[[k]]))
    }
  }
  expect_true(any(!inside))
  # Straddling the limit: 2147483644 rounds down, the tie 2147483645 to
  # even (down), and 2147483646 up past it.
  ok <- zutable(x = c(2147483644L, 2147483645L, -2147483644L, -2147483645L))
  expect_identical(ok[select = .(r = round(x, -1L))]$r,
                   c(2147483640L, 2147483640L, -2147483640L, -2147483640L))
  expect_error(zutable(x = 2147483646L)[select = .(r = round(x, -1L))],
               class = "zutable_value_error")
  expect_error(zutable(x = -2147483646L)[select = .(r = round(x, -1L))],
               class = "zutable_value_error")
})

test_that("string functions take U+FFFE and U+FFFF, noncharacters, as text (#129)", {
  s <- c("\uffff", "a\uffffb", " \ufffe\t", "\uffffT", "\u00e9\uffffz", "\ufffe\uffff", NA)
  up <- function(x) zt_platform_case(x, upper = TRUE)
  lo <- function(x) zt_platform_case(x, upper = FALSE)
  for (ex in c("kernel", "reference")) {
    z <- zutable(s = s)
    r <- with_executor(ex, z[select = .(u = upper(s), l = lower(s), t = trim(s), n = nchar(s),
                                         c = concat(s, "x"), b = substr(s, 2L, 2L))])
    # A noncharacter has no case and is kept; the letters around it are
    # mapped as anywhere (D67, and the platform's mapping for the rest).
    expect_identical(r$u, c("\uffff", "A\uffffB", " \ufffe\t", "\uffffT",
                            paste0(up("\u00e9"), "\uffffZ"), "\ufffe\uffff", NA), info = ex)
    expect_identical(r$l, c("\uffff", "a\uffffb", " \ufffe\t", "\ufffft",
                            paste0(lo("\u00e9"), "\uffffz"), "\ufffe\uffff", NA), info = ex)
    expect_identical(r$t, c("\uffff", "a\uffffb", "\ufffe", "\uffffT", "\u00e9\uffffz",
                            "\ufffe\uffff", NA), info = ex)
    expect_identical(r$n, c(1L, 3L, 3L, 2L, 3L, 2L, NA), info = ex)
    expect_identical(Encoding(r$u[1:6]), rep("UTF-8", 6L), info = ex)
    expect_identical(Encoding(r$t[c(1:3, 5:6)]), rep("UTF-8", 5L), info = ex)
    # cast() to bool refuses them as it refuses any other text, by class.
    for (v in s[1:6]) {
      expect_error(with_executor(ex, zutable(s = v)[select = .(b = cast(s, bool))]),
                   class = "zutable_value_error", info = paste(ex, v))
    }
    ok <- with_executor(ex, zutable(s = c(" t\t", "FALSE"))[select = .(b = cast(s, bool))])
    expect_identical(ok$b, c(TRUE, FALSE), info = ex)
  }
  # Every vocabulary function over a string column holding them gives a
  # result or a classed zutable error, never a bare simpleError.
  withr::local_seed(129)
  for (entry in zt_vocab) {
    for (sg in entry$sigs) {
      for (ids in sig_instances(sg)) {
        if (!"string" %in% ids || !all(ids %in% sql_args)) next
        cols <- vocab_columns(ids, 6L)
        for (j in which(ids == "string")) cols[[j]] <- s[1:6]
        node <- tryCatch(vocab_node(entry$name, ids), zutable_type_error = function(e) NULL)
        if (is.null(node)) next
        res <- tryCatch(zt_eval(node, cols, 6L), zutable_error = function(e) "classed")
        expect_false(is.null(res), info = entry$name)
      }
    }
  }
})
