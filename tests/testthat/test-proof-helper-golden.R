# The golden helpers decide whether a model and zutable agree, so a wrong
# helper would turn a failure into a pass: each is checked against an
# answer it did not compute.

test_that("read_golden() reads the writer's doubles and strings exactly", {
  w <- read_golden(golden_path("writer.txt"))
  expected <- c(
    0.1, 1 / 3, -2.5, 3, 4294967294, 2^53, 2^53 + 2, 2^-1074,
    .Machine$double.xmax, .Machine$double.xmin, 0, Inf, -Inf, NaN
  )
  expect_identical(w$doubles, expected)
  # -0 is written with its sign: identical() does not tell it from 0.
  expect_identical(1 / w$negative_zero, -Inf)
  strings <- c("plain", "", "NA", "a \"q\" \\ b", "tab\there", "line\nbreak",
               "é", "日本", "\U0001F600")
  expect_identical(w$strings, strings)
  expect_identical(lapply(w$strings, charToRaw), lapply(enc2utf8(strings), charToRaw))
  expect_identical(w$int32, c(-2147483647L, 0L, 2147483647L, NA))
})

test_that("golden_diff() is empty for a case and zutable's own result", {
  case <- golden_case("core", "sum_count_by_g", "duplicate_keys")
  result <- golden_plans$core$sum_count_by_g(golden_table(case$input$x))
  expect_identical(golden_diff(result, case$expected), character())
})

test_that("golden_diff() reports one expected row edited, in every column type", {
  case <- golden_case("core", "sum_count_by_g", "duplicate_keys")
  result <- golden_plans$core$sum_count_by_g(golden_table(case$input$x))
  edits <- list(
    g = function(x) replace(x, 1L, "z"),
    g = function(x) replace(x, 1L, NA),
    s = function(x) replace(x, 1L, x[[1L]] + 1),
    s = function(x) replace(x, 1L, NA),
    n = function(x) replace(x, 1L, x[[1L]] + 1L)
  )
  for (i in seq_along(edits)) {
    col <- names(edits)[[i]]
    edited <- case$expected
    edited$columns[[col]] <- edits[[i]](edited$columns[[col]])
    expect_match(golden_diff(result, edited), paste0("column ", col), all = FALSE)
  }
})

test_that("golden_diff() reports a bool, an int32 key and a row edited", {
  case <- golden_case("core", "count_by_f", "duplicate_keys")
  result <- golden_plans$core$count_by_f(golden_table(case$input$x))
  edited <- case$expected
  edited$columns$f <- rev(edited$columns$f)
  expect_match(golden_diff(result, edited), "column f", all = FALSE)

  case <- golden_case("core", "sum_by_v", "duplicate_keys")
  result <- golden_plans$core$sum_by_v(golden_table(case$input$x))
  edited <- case$expected
  edited$columns$v[[1L]] <- edited$columns$v[[1L]] + 1L
  expect_match(golden_diff(result, edited), "column v", all = FALSE)

  edited <- case$expected
  edited$columns <- lapply(edited$columns, function(x) x[-1L])
  expect_match(golden_diff(result, edited), "rows", all = FALSE)
})

test_that("golden_diff() reports a schema that differs", {
  case <- golden_case("core", "sum_count_by_g", "single")
  result <- golden_plans$core$sum_count_by_g(golden_table(case$input$x))

  edited <- case$expected
  edited$nullable[["n"]] <- TRUE
  expect_match(golden_diff(result, edited), "nullable", all = FALSE)

  edited <- case$expected
  edited$types[["n"]] <- "float64"
  edited$columns$n <- as.double(edited$columns$n)
  expect_match(golden_diff(result, edited), "type", all = FALSE)

  edited <- case$expected
  names(edited$types)[1:2] <- names(edited$types)[2:1]
  expect_match(golden_diff(result, edited), "columns", all = FALSE)
})

test_that("golden_diff() takes float64 within the tolerance and reports it", {
  case <- golden_case("core", "sum_count_all", "single")
  result <- golden_plans$core$sum_count_all(golden_table(case$input$x))
  near <- case$expected
  near$columns$s <- near$columns$s * (1 + 1e-12)
  d <- golden_diff(result, near)
  expect_identical(as.vector(d), character())
  expect_match(attr(d, "inexact"), "column s")

  far <- case$expected
  far$columns$s <- far$columns$s * (1 + 1e-6)
  expect_match(golden_diff(result, far), "column s")
})

test_that("golden float64 comparison tells NA, NaN, Inf and numbers apart", {
  values <- c(NA, NaN, Inf, -Inf, 1, 0)
  for (i in seq_along(values)) {
    for (j in seq_along(values)) {
      bad <- golden_float_bad(values[[i]], values[[j]])
      expect_identical(bad, i != j, label = paste(values[[i]], values[[j]]))
    }
  }
})

test_that("expect_golden() fails on an edited row and passes otherwise", {
  case <- golden_case("core", "filter_f", "duplicate_keys")
  result <- golden_plans$core$filter_f(golden_table(case$input$x))
  expect_success(expect_golden(result, case$expected))
  edited <- case$expected
  edited$columns$v[[1L]] <- 99L
  expect_failure(expect_golden(result, edited), "column v")
})
