# The range of a date (D66, #128): whole days within 2^31 - 2 of 1970-01-01,
# DuckDB's finite DATE, where 2^31 - 1 days is infinity. Every route a date
# enters by, and every function that makes one, is straddled at the limit.

test_that("dates enter up to the limit and no further, by every route (#128)", {
  lim <- date_limit()
  inside <- days_date(c(lim - 1, lim, -(lim - 1), -lim))
  z <- zutable(d = inside)
  expect_identical(unclass(z$d), c(lim - 1, lim, -(lim - 1), -lim))
  expect_identical(unclass(as_zutable(data.frame(d = inside))$d), unclass(inside))
  ints <- structure(c(-1L, 1L) * as.integer(lim), class = "Date")
  expect_identical(as.double(unclass(zutable(d = ints)$d)), c(-lim, lim))
  for (v in list(lim + 1, -(lim + 1), 2^31, Inf, -Inf, 1e300)) {
    d <- days_date(c(0, v))
    info <- format(v)
    expect_error(zutable(d = d), class = "zutable_value_error", info = info)
    expect_error(as_zutable(data.frame(d = d)), class = "zutable_value_error", info = info)
    expect_error(as_zutable(list(d = d), schema(d = date)), class = "zutable_value_error",
                 info = info)
    expect_error(conform(data.frame(d = d), schema(d = date)), class = "zutable_value_error",
                 info = info)
    expect_error(zutable(s = data.frame(d = d)), class = "zutable_value_error", info = info)
    u <- zutable(d = days_date(c(1, 2)))
    expect_error(u$d <- d, class = "zutable_value_error", info = info)
    expect_error(u[2, "d"] <- days_date(v), class = "zutable_value_error", info = info)
    expect_error(u[["d"]] <- d, class = "zutable_value_error", info = info)
    expect_identical(unclass(u$d), c(1, 2), info = info)
  }
  # An integer-backed Date at R's largest integer is one day past the limit.
  big <- structure(c(0L, .Machine$integer.max), class = "Date")
  expect_error(zutable(d = big), class = "zutable_value_error")
})

test_that("r() results, caller constants and updates refuse dates past the limit (#128)", {
  lim <- date_limit()
  for (ex in c("kernel", "reference")) {
    withr::local_options(zutable.executor = ex)
    z <- zutable(i = 1:2, d = days_date(c(0, 1)))
    ok <- z[select = .(e = r(days_date(c(lim, -lim)), date))]
    expect_identical(unclass(ok$e), c(lim, -lim), info = ex)
    at <- days_date(lim)
    expect_identical(unclass(z[select = .(e = ..at)]$e), c(lim, lim), info = ex)
    expect_identical(nrow(z[d < ..at]), 2L, info = ex)
    for (v in list(lim + 1, -(lim + 1), Inf, -Inf)) {
      info <- paste(ex, format(v))
      out <- days_date(c(0, v))
      one <- days_date(v)
      expect_error(z[select = .(e = r(out, date))], class = "zutable_value_error", info = info)
      expect_error(z[, d := r(out, date)], class = "zutable_value_error", info = info)
      expect_error(z[select = .(e = ..one)], class = "zutable_value_error", info = info)
      expect_error(z[d < ..one], class = "zutable_value_error", info = info)
      expect_error(z[d %in% out], class = "zutable_value_error", info = info)
      expect_identical(unclass(z$d), c(0, 1), info = info)
    }
    # A fraction of a day, or NaN (D63), is refused by these routes too.
    frac <- days_date(0.5)
    nan <- days_date(NaN)
    expect_error(z[select = .(e = r(days_date(c(0.5, 1)), date))],
                 class = "zutable_value_error", info = ex)
    expect_error(z[select = .(e = ..frac)], class = "zutable_value_error", info = ex)
    expect_error(z[select = .(e = ..nan)], class = "zutable_value_error", info = ex)
  }
})

test_that("date arithmetic past the limit is a value error, as int32 overflow is (#128)", {
  lim <- date_limit()
  imax <- .Machine$integer.max
  lim_i <- as.integer(lim)
  at <- function(days, e) {
    z <- zutable(d = days_date(days), one = 1L)
    unclass(eval(substitute(z[select = .(e = E)], list(E = e)))$e)
  }
  for (ex in c("kernel", "reference")) {
    withr::local_options(zutable.executor = ex)
    expect_identical(at(lim - 1, quote(d + one)), lim, info = ex)
    expect_identical(at(lim - 1, quote(one + d)), lim, info = ex)
    expect_identical(at(lim - 1, quote(d - -one)), lim, info = ex)
    expect_identical(at(-(lim - 1), quote(d - one)), -lim, info = ex)
    expect_identical(at(-(lim - 1), quote(d + -one)), -lim, info = ex)
    expect_identical(at(0, quote(d + ..lim_i)), lim, info = ex)
    expect_identical(at(0, quote(d - ..lim_i)), -lim, info = ex)
    for (e in list(quote(d + one), quote(one + d), quote(d - -one), quote(d + ..imax))) {
      expect_error(at(lim, e), class = "zutable_value_error", info = paste(ex, deparse(e)))
    }
    for (e in list(quote(d - one), quote(d + -one), quote(d - ..imax))) {
      expect_error(at(-lim, e), class = "zutable_value_error", info = paste(ex, deparse(e)))
    }
    expect_error(at(0, quote(d + ..imax)), class = "zutable_value_error", info = ex)
    expect_error(at(0, quote(d - ..imax)), class = "zutable_value_error", info = ex)
    z <- zutable(d = days_date(c(lim - 1, lim)), one = 1L)
    # In `where` the overflow is an error, not a row kept or dropped.
    expect_error(z[d + one > d], class = "zutable_value_error", info = ex)
    u <- copy(z)
    expect_error(u[, d := d + one], class = "zutable_value_error", info = ex)
    expect_identical(unclass(u$d), c(lim - 1, lim), info = ex)
    # The difference of two dates in range can leave int32: int32's overflow.
    w <- zutable(a = days_date(lim), b = days_date(-lim))
    expect_error(w[select = .(e = a - b)], class = "zutable_value_error", info = ex)
  }
})

test_that("date_trunc() of a date past the limit is a value error (#128)", {
  lim <- date_limit()
  trunc_at <- function(days, unit) {
    z <- zutable(d = days_date(days))
    unclass(z[select = .(e = date_trunc(..unit, d))]$e)
  }
  for (ex in c("kernel", "reference")) {
    withr::local_options(zutable.executor = ex)
    # -lim is Thursday, June 25 of the year -5877641 (5877642 BC); lim is
    # Thursday, July 10 of 5881580.
    for (unit in c("week", "month", "quarter", "year")) {
      expect_error(trunc_at(-lim, unit), class = "zutable_value_error", info = paste(ex, unit))
      expect_lte(abs(trunc_at(lim, unit)), lim)
    }
    expect_identical(trunc_at(c(-lim, lim), "day"), c(-lim, lim), info = ex)
    expect_identical(trunc_at(c(-lim + 4, lim), "week"), c(-lim + 4, lim - 3), info = ex)
    expect_error(trunc_at(-lim + 3, "week"), class = "zutable_value_error", info = ex)
    # July 1 of that year is the first month to start inside the range.
    expect_identical(trunc_at(-2147483640, "month"), -2147483640, info = ex)
    expect_error(trunc_at(-2147483641, "month"), class = "zutable_value_error", info = ex)
  }
})

test_that("casts from a date at the limit refuse what the target cannot hold (#128)", {
  lim <- date_limit()
  z <- zutable(d = days_date(c(lim, -lim)))
  expect_identical(z[select = .(s = cast(d, string))]$s, c("+5881580-07-10", "-5877641-06-25"))
  expect_error(z[select = .(t = cast(d, timestamp("us", "UTC")))], class = "zutable_value_error")
})

test_that("the limit is DuckDB's finite DATE, and both executors agree at it (#128)", {
  skip_if_not_installed("duckdb")
  skip_if_not_installed("DBI")
  skip_conformance_under_torture()
  con <- duck_connect()
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  lim <- date_limit()
  # The oracle for the constant: DuckDB reads one day further as infinity.
  df <- data.frame(d = days_date(c(lim, -lim, lim + 1, -(lim + 1))))
  duckdb::duckdb_register(con, "lim", df)
  got <- DBI::dbGetQuery(con, "SELECT isfinite(d) AS f FROM lim")$f
  expect_identical(got, c(TRUE, TRUE, FALSE, FALSE))
  near <- c(lim - 1, lim, -(lim - 1), -lim, -lim + 3, -lim + 4, -2147483640, -2147483641, 0)
  ints <- c(1L, -1L, 0L, 3L, .Machine$integer.max, -.Machine$integer.max)
  edge <- days_date(lim)
  s <- schema(d = date, i = int32)
  exprs <- list(
    quote(d + i), quote(i + d), quote(d - i), quote(date_trunc("day", d)),
    quote(date_trunc("week", d)), quote(date_trunc("month", d)),
    quote(date_trunc("quarter", d)), quote(date_trunc("year", d)), quote(date_trunc("hour", d)),
    quote(cast(d, timestamp("us", "UTC"))), quote(d == ..edge), quote(d - ..edge)
  )
  compared <- 0L
  for (e in exprs) {
    node <- zt_translate(e, s, environment())
    for (dv in near) {
      for (iv in ints) {
        out <- duck_outcome(con, node, list(d = days_date(dv), i = iv))
        info <- sprintf("%s at d = %.0f, i = %d: local %s, duckdb %s\n%s", deparse(e), dv, iv,
                        show_outcome(out$local), show_outcome(out$duck), out$sql)
        expect_identical(is.null(out$local), is.null(out$duck), info = info)
        if (!is.null(out$local) && !is.null(out$duck)) {
          expect_true(same_values(out$local, out$duck, node$type), info = info)
        }
        compared <- compared + 1L
      }
    }
  }
  expect_identical(compared, length(exprs) * length(near) * length(ints))
})
