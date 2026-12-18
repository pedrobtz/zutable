test_that("aggregates by a key agree with base R", {
  withr::local_seed(11)
  df <- bracket_frame(200L)
  z <- as_zutable(df)
  r <- z[, .(s = sum(px), m = mean(px), n = count(), hi = max(px), lo = min(px)),
         by = k]
  ok <- !is.na(df$k)
  # Base R drops NA keys, so they are compared apart.
  keys <- unique(df$k[ok])
  expect_identical(r$k[!is.na(r$k)], keys)
  rr <- r[!is.na(k)]
  expect_equal(rr$s, as.vector(tapply(df$px, df$k, sum)[as.character(keys)]))
  expect_equal(rr$m, as.vector(tapply(df$px, df$k, mean)[as.character(keys)]))
  expect_identical(rr$n, as.integer(table(df$k)[as.character(keys)]))
  expect_identical(rr$hi, as.vector(tapply(df$px, df$k, max)[as.character(keys)]))
  expect_identical(rr$lo, as.vector(tapply(df$px, df$k, min)[as.character(keys)]))
  agg <- stats::aggregate(px ~ k, data = df, FUN = sum)
  expect_equal(rr$s[order(rr$k)], agg$px[order(agg$k)])
  rs <- rowsum(df$px[ok], df$k[ok], reorder = FALSE)
  expect_equal(rr$s, unname(rs[as.character(keys), 1L]))
})

test_that("NA is a group, and groups come in order of first appearance", {
  z <- zutable(g = c("b", NA, "a", "b", NA, "c"), x = 1:6)
  r <- z[, .(n = count(), s = sum(x)), by = g]
  expect_identical(r$g, c("b", NA, "a", "c"))
  expect_identical(r$n, c(2L, 2L, 1L, 1L))
  expect_identical(r$s, c(5, 7, 3, 6))
  # NaN and NA are different groups; 0 and -0 are one.
  w <- zutable(v = c(NaN, NA, 0, -0, NaN), x = 1:5)
  expect_identical(w[, .(n = count()), by = v]$n, c(2L, 1L, 2L))
})

test_that("several keys, named key expressions, and a character vector", {
  withr::local_seed(12)
  df <- bracket_frame(120L)
  z <- as_zutable(df)
  r <- z[, .(n = count()), by = .(g, f = flag)]
  key <- paste(df$g, df$flag)
  expect_identical(r$n, as.integer(table(factor(key, levels = unique(key)))))
  expect_identical(names(r), c("g", "f", "n"))
  m <- z[, .(n = count()), by = .(mon = date_trunc("month", day))]
  expect_identical(m$mon, unique(as.Date(format(df$day, "%Y-%m-01"))))
  keys <- c("g", "k")
  expect_identical(plain(z[, .(n = count()), by = keys]),
                   plain(z[, .(n = count()), by = .(g, k)]))
})

test_that("a summary without by is one row, also over no rows", {
  z <- zutable(x = c(1, 2, NA))
  r <- z[select = .(n = count(), s = sum(x), m = mean(x))]
  expect_identical(plain(r), data.frame(n = 3L, s = 3, m = 1.5))
  e <- z[x > 10, .(n = count(), s = sum(x))]
  expect_identical(plain(e), data.frame(n = 0L, s = NA_real_))
  expect_identical(nrow(z[x > 10, .(n = count()), by = x]), 0L)
})

test_that("having filters groups and may name results or aggregate inputs", {
  z <- zutable(g = c("a", "a", "b", "c", "c", "c"), x = c(1, 2, 3, 4, 5, 6))
  expect_identical(z[, .(n = count()), by = g, having = n > 1]$g, c("a", "c"))
  expect_identical(z[, .(n = count()), by = g, having = sum(x) == 3]$g, c("a", "b"))
  expect_identical(z[, .(n = count()), by = g, having = sum(x) > 3]$g, "c")
  expect_identical(z[by = g, having = max(x) < 4]$g, c("a", "b"))
  expect_identical(z[, .(n = count()), by = g, having = n > 1, order = desc(n)]$g,
                   c("c", "a"))
})

test_that("key expressions in select; keys come first", {
  z <- zutable(id = c(2L, 1L, 2L), x = c(1, 2, 3))
  r <- z[, .(s = sum(x), twice = id * 2L), by = id]
  expect_identical(names(r), c("id", "s", "twice"))
  expect_identical(r$twice, c(4L, 2L))
  expect_identical(names(z[, .(id, s = sum(x)), by = id]), c("id", "s"))
})

test_that("refusals in aggregate queries", {
  z <- zutable(g = c("a", "b"), x = c(1, 2), l = list(1L, 2L))
  expect_error(z[, .(x), by = g], class = "zutable_type_error")
  expect_error(z[, .(y = x + sum(x)), by = g], class = "zutable_type_error")
  expect_error(z[, .(n = count()), by = g, having = x > 1], class = "zutable_type_error")
  expect_error(z[, .(n = count()), by = g, having = count()], class = "zutable_type_error")
  expect_error(z[, .(n = count()), by = g, having = over(sum(x), by = g) > 1],
               class = "zutable_syntax_error")
  expect_error(z[, .(g = count()), by = g], class = "zutable_schema_error")
  expect_error(z[, .(n = count()), by = .(g, g)], class = "zutable_schema_error")
  expect_error(z[, .(n = count()), by = nope], class = "zutable_syntax_error")
  expect_error(z[, .(n = count()), by = .(x + 1)], class = "zutable_syntax_error")
  expect_error(z[, .(n = count()), by = .(s = sum(x))], class = "zutable_type_error")
  expect_error(z[, .(n = count()), by = l], class = "zutable_type_error")
  expect_error(z[, .(n = count()), by = 3], class = "zutable_syntax_error")
  expect_error(z[, .(n = count()), by = g, order = x], class = "zutable_syntax_error")
  expect_error(z[sum(x) > 1, .(n = count()), by = g], class = "zutable_type_error")
})

test_that("the aggregate plan's schema describes the result", {
  z <- as_zutable(data.frame(g = c("a", "b"), x = c(1L, 2L)),
                  schema(g = not_null(string), x = int32))
  r <- z[, .(n = count(), s = sum(x), f = first(x)), by = g]
  s <- schema(r)
  expect_identical(format(s), c("g not_null(string)", "n not_null(int32)",
                                "s float64", "f int32"))
  for (f in s$fields) expect_null(vector_problem(r[[f$name]], f$type))
})

test_that("decimal keys group and dedupe by value (#88)", {
  dec <- function(v) structure(v, scale = 2L, class = c("decimal", "vctrs_vctr"))
  z <- zutable(d = dec(c("0.00", "-0.00", "1.50", "1.5", NA, "01.50")), n = 1:6,
               g = c(1L, 1L, 1L, 1L, 2L, 2L))
  for (ex in c("kernel", "reference")) {
    withr::local_options(zutable.executor = ex)
    r <- z[, .(s = sum(n)), by = d]
    expect_identical(zt_strip(r$d), c("0.00", "1.50", NA), info = ex)
    expect_identical(r$s, c(3, 13, 5), info = ex)
    expect_identical(z[, .(s = sum(n)), by = .(g, d)]$s, c(3, 7, 5, 6), info = ex)
    expect_identical(nrow(z[, .(d), distinct = TRUE]), 3L, info = ex)
  }
})

test_that("an aggregate in having reads the input, a bare name the result (#123)", {
  x <- zutable(g = c("a", "a", "b"), v = c(1, 5, 2), w = c(10, 20, 30))
  for (ex in c("kernel", "reference")) {
    # max() over the input v (5 and 2), not over the result v (6 and 2).
    r <- with_executor(ex, x[, .(v = sum(v)), by = g, having = max(v) > 5.5])
    expect_identical(nrow(r), 0L, info = ex)
    # A bare v is the result's; count(g) counts the group's rows of key g.
    r <- with_executor(ex, x[, .(v = sum(v)), by = g, having = v > 5.5 & count(g) > 1L])
    expect_identical(plain(r), data.frame(g = "a", v = 6), info = ex)
    r <- with_executor(ex, x[, .(v = sum(v)), by = g, having = sum(v + w) > 35])
    expect_identical(r$g, "a", info = ex)
    r <- with_executor(ex, x[, .(v = sum(v)), by = g, having = count(v) == 2L])
    expect_identical(r$g, "a", info = ex)
  }
})

test_that("an aggregate in having over a result-only column is refused (#123)", {
  x <- zutable(g = c("a", "a", "b"), v = c(1, 5, 2))
  expect_error(x[, .(s = sum(v)), by = g, having = max(s) > 5],
               class = "zutable_type_error")
  expect_error(x[, .(s = sum(v)), by = g, having = sum(s + 1) > 5],
               class = "zutable_type_error")
  expect_error(x[, .(n = count()), by = .(k = g), having = count(k) > 1L],
               class = "zutable_type_error")
  expect_snapshot(x[, .(s = sum(v)), by = g, having = max(s) > 5], error = TRUE)
  # ..s forces the caller's s, a constant repeated over the group's rows.
  s <- 7
  for (ex in c("kernel", "reference")) {
    r <- with_executor(ex, x[, .(s = sum(v)), by = g, having = count(..s) > 1L])
    expect_identical(r$g, "a", info = ex)
  }
})

test_that("an aggregate of a caller constant counts the group's rows (#124)", {
  x <- zutable(g = c("a", "a", "b"), v = c(1, 5, 2))
  n <- 1
  for (ex in c("kernel", "reference")) {
    r <- with_executor(ex, x[, .(c = count(n)), by = g])
    expect_identical(plain(r), data.frame(g = c("a", "b"), c = c(2L, 1L)), info = ex)
    r <- with_executor(ex, x[v > 10, .(c = count(n))])
    expect_identical(r$c, 0L, info = ex)
  }
})

test_that("an aggregate of a constant is computed over the group's rows, not folded (#126)", {
  x <- zutable(g = c("a", "a", "b"), v = 1:3, one = 1L, two = 2, yes = TRUE, k = "k")
  # The oracle: the same query over columns that hold the constants, the
  # rows D52 says a constant is repeated over.
  for (ex in c("kernel", "reference")) {
    got <- with_executor(ex, x[, .(s = sum(1L), m = mean(2), lo = min(1L), hi = max("k"),
                                   f = first(1L), l = last(2), an = any(TRUE), al = all(TRUE),
                                   cd = count_distinct(1L), c = count(1L)), by = g])
    want <- with_executor(ex, x[, .(s = sum(one), m = mean(two), lo = min(one), hi = max(k),
                                    f = first(one), l = last(two), an = any(yes), al = all(yes),
                                    cd = count_distinct(one), c = count(one)), by = g])
    expect_identical(plain(got), plain(want), info = ex)
    expect_identical(got$s, c(2, 1), info = ex)
    expect_identical(schema(got)$fields$s$type$id, "float64", info = ex)
    # Without by: one row over the table's three rows, and SQL's NA over none.
    all3 <- with_executor(ex, x[, .(s = sum(1L), lo = min(1L))])
    expect_identical(plain(all3), data.frame(s = 3, lo = 1L), info = ex)
    none <- with_executor(ex, x[v > 10L, .(s = sum(1L), lo = min(1L), an = any(TRUE))])
    expect_identical(plain(none), data.frame(s = NA_real_, lo = NA_integer_, an = NA),
                     info = ex)
    # In having, too: group a has sum(1L) = 2.
    h <- with_executor(ex, x[, .(n = count()), by = g, having = sum(1L) > 1])
    expect_identical(h$g, "a", info = ex)
    # A constant from the caller's frame is the same constant.
    c1 <- 1L
    r <- with_executor(ex, x[, .(s = sum(c1), t = sum(..c1)), by = g])
    expect_identical(r$s, c(2, 1), info = ex)
    expect_identical(r$t, c(2, 1), info = ex)
    # over() of a constant, per partition.
    w <- with_executor(ex, x[select = .(v, s = over(sum(1L), by = g))])
    expect_identical(w$s, c(2, 2, 1), info = ex)
  }
  # The plan records the aggregate, not a literal.
  p <- zt_plan(function(t) t[, .(s = sum(1L)), by = g], schema(x))
  expect_true(any(grepl('"sum"', deparse(p), fixed = TRUE)))
})
