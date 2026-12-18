# DuckDB as the oracle for aggregate queries: a fixed corpus, each query
# with its SQL written by hand, compared after sorting by every column
# (DuckDB promises no group order; zutable's is tested on its own).

test_that("aggregate queries agree with DuckDB", {
  skip_if_not_installed("duckdb")
  skip_if_not_installed("DBI")
  skip_conformance_under_torture()
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  withr::local_seed(14)
  df <- bracket_frame(150L)
  z <- as_zutable(df)
  duckdb::duckdb_register(con, "t", df)
  cases <- list(
    list(quote(z[, .(n = count(), s = sum(px)), by = g]),
         "SELECT g, CAST(count(*) AS INTEGER) n, sum(px) s FROM t GROUP BY g"),
    list(quote(z[, .(m = mean(px), c = count(k)), by = .(g, flag)]),
         "SELECT g, flag f, avg(px) m, CAST(count(k) AS INTEGER) c FROM t GROUP BY g, flag"),
    list(quote(z[px > 0, .(hi = max(px), lo = min(g)), by = k]),
         "SELECT k, max(px) hi, min(g) lo FROM t WHERE px > 0 GROUP BY k"),
    list(quote(z[, .(n = count()), by = k, having = n > 25]),
         "SELECT k, CAST(count(*) AS INTEGER) n FROM t GROUP BY k HAVING count(*) > 25"),
    list(quote(z[select = .(n = count(), s = sum(k), d = count_distinct(g))]),
         "SELECT CAST(count(*) AS INTEGER) n, sum(k) s, CAST(count(DISTINCT g) AS INTEGER) d FROM t"),
    list(quote(z[, .(a = any(flag), b = all(flag)), by = g]),
         "SELECT g, bool_or(flag) a, bool_and(flag) b FROM t GROUP BY g"),
    list(quote(z[, .(n = count()), by = .(mon = date_trunc("month", day))]),
         "SELECT CAST(date_trunc('month', day) AS DATE) mon, CAST(count(*) AS INTEGER) n FROM t GROUP BY 1"),
    list(quote(z[select = .(id, s = over(sum(px), by = g))]),
         "SELECT id, sum(px) OVER (PARTITION BY g) s FROM t")
  )
  for (case in cases) {
    got <- sorted_frame(eval(case[[1L]]))
    want <- DBI::dbGetQuery(con, case[[2L]])
    names(want) <- names(got)
    want <- sorted_frame(want)
    for (nm in names(got)) {
      if (is.double(got[[nm]])) {
        expect_equal(got[[nm]], as.double(want[[nm]]), tolerance = 1e-12,
                     info = paste(deparse(case[[1L]]), nm))
      } else {
        expect_identical(got[[nm]], want[[nm]], info = paste(deparse(case[[1L]]), nm))
      }
    }
  }
})

test_that("having agrees with DuckDB: aggregates read the input (#123, #124)", {
  skip_if_not_installed("duckdb")
  skip_if_not_installed("DBI")
  skip_conformance_under_torture()
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  withr::local_seed(123)
  df <- bracket_frame(400L)
  z <- as_zutable(df)
  duckdb::duckdb_register(con, "t", df)
  one <- 1
  cases <- list(
    list(quote(z[, .(px = sum(px)), by = g, having = max(px) > 4]),
         "SELECT g, sum(px) px FROM t GROUP BY g HAVING max(px) > 4"),
    list(quote(z[, .(px = sum(px)), by = g, having = sum(px) > 0]),
         "SELECT g, sum(px) px FROM t GROUP BY g HAVING sum(px) > 0"),
    list(quote(z[, .(px = sum(px)), by = g, having = sum(px * 1) > 0]),
         "SELECT g, sum(px) px FROM t GROUP BY g HAVING sum(px * 1) > 0"),
    list(quote(z[, .(px = sum(px)), by = g, having = sum(coalesce(px, 0)) > 0]),
         "SELECT g, sum(px) px FROM t GROUP BY g HAVING sum(coalesce(px, 0)) > 0"),
    list(quote(z[, .(px = sum(px)), by = g, having = px > 0 & sum(px + k) > 0]),
         "SELECT g, sum(px) px FROM t GROUP BY g HAVING sum(px) > 0 AND sum(px + k) > 0"),
    list(quote(z[, .(px = sum(px)), by = g, having = count(px) > 60L]),
         "SELECT g, sum(px) px FROM t GROUP BY g HAVING count(px) > 60"),
    list(quote(z[, .(k = mean(px)), by = g, having = count(k) > 50L & mean(k) > 1]),
         "SELECT g, avg(px) k FROM t GROUP BY g HAVING count(k) > 50 AND avg(k) > 1"),
    list(quote(z[, .(s = sum(px)), by = g, having = count(g) > 60L]),
         "SELECT g, sum(px) s FROM t GROUP BY g HAVING count(g) > 60"),
    list(quote(z[, .(m = mean(px), n = count()), by = .(g, flag),
                 having = mean(px) > 0 & n > 5L & max(k) == 7L]),
         paste("SELECT g, flag, avg(px) m, CAST(count(*) AS INTEGER) n FROM t",
               "GROUP BY g, flag HAVING avg(px) > 0 AND count(*) > 5 AND max(k) = 7")),
    list(quote(z[px > 100, .(px = sum(px)), having = count(px) == 0L]),
         "SELECT sum(px) px FROM t WHERE px > 100 HAVING count(px) = 0"),
    list(quote(z[, .(c = count(one)), by = g]),
         "SELECT g, CAST(count(1) AS INTEGER) c FROM t GROUP BY g")
  )
  for (case in cases) {
    for (ex in c("kernel", "reference")) {
      got <- sorted_frame(with_executor(ex, eval(case[[1L]])))
      want <- DBI::dbGetQuery(con, case[[2L]])
      names(want) <- names(got)
      want <- sorted_frame(want)
      info <- paste(ex, deparse(case[[1L]]))
      expect_identical(nrow(got), nrow(want), info = info)
      for (nm in names(got)) {
        if (is.double(got[[nm]])) {
          expect_equal(got[[nm]], as.double(want[[nm]]), tolerance = 1e-12, info = info)
        } else {
          expect_identical(got[[nm]], want[[nm]], info = info)
        }
      }
    }
  }
  # DuckDB refuses an aggregate over an alias the table lacks, as zutable does.
  expect_error(DBI::dbGetQuery(con, "SELECT g, sum(px) s FROM t GROUP BY g HAVING max(s) > 0"))
  expect_error(z[, .(s = sum(px)), by = g, having = max(s) > 0], class = "zutable_type_error")
})

test_that("aggregates of a constant agree with DuckDB's (#126)", {
  skip_if_not_installed("duckdb")
  skip_if_not_installed("DBI")
  skip_conformance_under_torture()
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  withr::local_seed(126)
  df <- bracket_frame(200L)
  z <- as_zutable(df)
  duckdb::duckdb_register(con, "t", df)
  cases <- list(
    list(quote(z[, .(s = sum(1L), m = mean(2), lo = min(3L), hi = max(4), c = count(1L),
                     d = count_distinct(5L), a = any(TRUE), b = all(FALSE)), by = g]),
         paste("SELECT g, sum(1) s, avg(2) m, min(3) lo, max(4) hi, CAST(count(1) AS INTEGER) c,",
               "CAST(count(DISTINCT 5) AS INTEGER) d, bool_or(TRUE) a, bool_and(FALSE) b",
               "FROM t GROUP BY g")),
    list(quote(z[select = .(s = sum(1L), lo = min(3L))]),
         "SELECT sum(1) s, min(3) lo FROM t"),
    list(quote(z[px > 1e9, .(s = sum(1L), lo = min(3L))]),
         "SELECT sum(1) s, min(3) lo FROM t WHERE px > 1e9"),
    list(quote(z[, .(n = count()), by = g, having = sum(1L) > 40]),
         "SELECT g, CAST(count(*) AS INTEGER) n FROM t GROUP BY g HAVING sum(1) > 40"),
    list(quote(z[, .(s = sum(px * 0 + 1)), by = k]),
         "SELECT k, sum(px * 0 + 1) s FROM t GROUP BY k"),
    list(quote(z[select = .(id, s = over(sum(1L), by = g))]),
         "SELECT id, sum(1) OVER (PARTITION BY g) s FROM t")
  )
  for (case in cases) {
    for (ex in c("kernel", "reference")) {
      got <- sorted_frame(with_executor(ex, eval(case[[1L]])))
      want <- DBI::dbGetQuery(con, case[[2L]])
      names(want) <- names(got)
      want <- sorted_frame(want)
      info <- paste(ex, deparse(case[[1L]]))
      expect_identical(nrow(got), nrow(want), info = info)
      for (nm in names(got)) {
        if (is.double(got[[nm]])) {
          expect_equal(got[[nm]], as.double(want[[nm]]), tolerance = 1e-12, info = info)
        } else {
          expect_identical(got[[nm]], want[[nm]], info = info)
        }
      }
    }
  }
})
