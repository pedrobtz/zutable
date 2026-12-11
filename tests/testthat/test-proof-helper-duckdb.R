# The DuckDB tests skip cleanly without their Suggests (#47). No CI leg
# runs the suite without duckdb or DBI: the nosuggests leg has no testthat
# either. So a child R, whose library path starts with a directory that
# hides one of them (a `duckdb` or `DBI` that is not an installed package),
# runs skip_if_no_duckdb(), and every test that reaches DuckDB calls it
# before it does.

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

test_that("skip_if_no_duckdb() skips without duckdb or without DBI", {
  skip_on_cran()
  expect_identical(duckdb_skip_child("duckdb"), "skipped")
  # duckdb imports DBI, so without DBI it does not load either.
  expect_identical(duckdb_skip_child("DBI"), "skipped")
  expect_identical(duckdb_skip_child(c("duckdb", "DBI")), "skipped")
  # The oracle: with both, the same child runs on.
  skip_if_not_installed("duckdb")
  skip_if_not_installed("DBI")
  expect_identical(duckdb_skip_child(), "ran")
})

test_that("every test that reaches DuckDB calls skip_if_no_duckdb() first", {
  files <- list.files(test_path(), pattern = "^test-.*[.]R$", full.names = TRUE)
  files <- files[basename(files) != "test-helper-duckdb.R"]
  reaches <- function(e) {
    any(grepl("duck_connect\\(|duckdb::|DBI::", deparse(e)))
  }
  found <- 0L
  for (file in files) {
    for (e in as.list(parse(file, keep.source = FALSE))) {
      if (!is.call(e) || !identical(e[[1L]], as.name("test_that"))) {
        next
      }
      body <- e[[3L]]
      stmts <- if (is.call(body) && identical(body[[1L]], as.name("{"))) {
        as.list(body)[-1L]
      } else {
        list(body)
      }
      first <- Position(reaches, stmts)
      if (is.na(first)) {
        next
      }
      found <- found + 1L
      skips <- Position(
        function(s) identical(s, quote(skip_if_no_duckdb())),
        stmts
      )
      expect_true(
        !is.na(skips) && skips < first,
        label = sprintf("%s: %s", basename(file), e[[2L]])
      )
    }
  }
  # The DuckDB goldens of test-golden-duckdb.R and test-golden-steps.R.
  expect_gte(found, 2L)
})
