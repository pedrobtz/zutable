# The Lean model of Stage 6's steps, distinct, sort, limit and join, against
# both of zutable's executors (design §5.1, §7): the rows
# lean/GenGolden.lean computed with the model, or the error it says
# zutable raises, compared with zutable's local executor and with its SQL
# emitter on DuckDB (helper-duckdb.R) on the same inputs. The inputs have
# ties, duplicate keys, NA, NaN and -0 (lean/Golden/Steps.lean).

test_that("each steps golden file records its plan, seed, Lean version and inputs", {
  files <- golden_files("steps")
  expect_gt(length(files), 0L)
  for (path in files) {
    g <- read_golden(path)
    expect_identical(g$format, 1L, label = basename(path))
    expect_identical(paste0(g$plan, ".txt"), basename(path))
    expect_type(g$seed, "integer")
    expect_match(g$lean, "^[0-9]+\\.[0-9]+\\.[0-9]+", label = basename(path))
    expect_gt(length(g$cases), 0L)
    args <- names(formals(golden_plans$steps[[g$plan]]))
    for (case in g$cases) {
      label <- paste(g$plan, case$table)
      expect_identical(names(case$input), args, label = label)
      expect_true(
        xor(is.null(case$expected), is.null(case$error)),
        label = label
      )
    }
  }
})

test_that("the steps golden plans and zutable's plans are the same queries", {
  goldens <- lapply(golden_files("steps"), read_golden)
  plans <- golden_plans$steps
  expect_setequal(vapply(goldens, `[[`, "", "plan"), names(plans))
  for (g in goldens) {
    expect_identical(golden_query(plans[[g$plan]]), g$query, label = g$plan)
  }
})

test_that("zutable's local executor gives the model's rows on every steps case", {
  expect_gt(golden_compare_set("steps", "local"), 0L)
})

test_that("DuckDB gives the model's rows on every steps case", {
  skip_if_no_duckdb()
  emit <- duck_emitter()
  con <- proof_duck_connect()
  expect_gt(golden_compare_set("steps", "duckdb", con, emit), 0L)
})

test_that("the steps inputs hold ties, duplicate keys, NA, NaN and -0", {
  inputs <- function(plan, name) {
    g <- read_golden(golden_path("steps", paste0(plan, ".txt")))
    lapply(g$cases, function(case) case$input[[name]])
  }
  # Every plan of one input runs on the same tables, every join on pairs.
  for (spec in list(c("sort_z", "x"), c("join_z", "x"), c("join_z", "y"))) {
    tables <- inputs(spec[[1L]], spec[[2L]])
    z <- unlist(lapply(tables, function(t) t$columns$z))
    expect_true(any(is.nan(z)), label = paste(spec, collapse = " "))
    expect_true(any(is.na(z) & !is.nan(z)), label = paste(spec, collapse = " "))
    expect_true(any(z %in% 0 & 1 / z < 0), label = paste(spec, collapse = " "))
    expect_true(any(z %in% 0 & 1 / z > 0), label = paste(spec, collapse = " "))
    key <- if (identical(spec[[2L]], "x")) "g" else "h"
    dup <- vapply(
      tables,
      function(t) anyDuplicated(t$columns[[key]]) > 0L,
      NA
    )
    expect_true(any(dup), label = paste(spec, collapse = " "))
    na <- vapply(tables, function(t) anyNA(t$columns[[key]]), NA)
    expect_true(any(na), label = paste(spec, collapse = " "))
  }
  # Rows equal in every column, for distinct and a stable sort.
  ties <- vapply(
    inputs("distinct_all", "x"),
    function(t) {
      df <- as.data.frame(t$columns, stringsAsFactors = FALSE)
      nrow(df) > 0L && anyDuplicated(df) > 0L
    },
    NA
  )
  expect_true(any(ties))
  # limit = 3 at one row fewer, as many, one more, and none.
  rows <- vapply(
    inputs("limit_3", "x"),
    function(t) length(t$columns$g),
    0L
  )
  expect_true(all(c(0L, 2L, 3L, 4L) %in% rows))
})

test_that("the model's distinct, sort and join follow zutable's rules", {
  # distinct: one NaN, one zero (-0 is 0), one NA, the first kept.
  case <- golden_case("steps", "distinct_z", "specials")
  z <- case$expected$columns$z
  expect_identical(sum(is.nan(z)), 1L)
  expect_identical(sum(z %in% 0), 1L)
  expect_identical(sum(is.na(z) & !is.nan(z)), 1L)
  # sort: NaN above every number, NA last, in both directions.
  up <- golden_case("steps", "sort_z", "specials")$expected$columns$z
  down <- golden_case("steps", "sort_desc_z", "specials")$expected$columns$z
  n <- length(up)
  expect_true(is.na(up[[n]]) && !is.nan(up[[n]]))
  expect_true(is.na(down[[n]]) && !is.nan(down[[n]]))
  expect_true(is.nan(up[[n - 1L]]))
  expect_true(is.nan(down[[1L]]))
  # A join's multiple = "error" on a key two rows of y share.
  expect_identical(
    golden_case("steps", "join_error", "duplicates")$error,
    "multiple"
  )
  # A full join with multiple = "last" adds the row of y it did not pick.
  full <- golden_case("steps", "join_full_last", "duplicates")
  left <- golden_case("steps", "join_last", "duplicates")
  expect_gt(
    length(full$expected$columns$g),
    length(left$expected$columns$g)
  )
})
