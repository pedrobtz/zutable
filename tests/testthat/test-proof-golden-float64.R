# The Lean model of float64 (Stage 5a, design D16) against zutable's local
# executor (design §7), on every float64 golden case: the rows
# lean/GenGolden.lean computed with the model at `Float`, or the value
# error it says zutable raises, compared with what zutable does for the
# same query. float64 values agree within the goldens' tolerance (design
# §7); NA, NaN and the infinities exactly. Disagreements zutable's design
# decides against zutable are in helper-golden-known.R, whose tests
# test-golden-vocab.R runs for every set.

test_that("each float64 golden file records its plan, seed, Lean version and entries", {
  files <- golden_files("float64")
  expect_gt(length(files), 0L)
  for (path in files) {
    g <- read_golden(path)
    expect_identical(g$format, 1L, label = basename(path))
    expect_identical(paste0(g$plan, ".txt"), basename(path))
    expect_type(g$seed, "integer")
    expect_gt(length(g$entries), 0L)
    expect_gt(length(g$cases), 0L)
    for (case in g$cases) {
      expect_true(
        xor(is.null(case$expected), is.null(case$error)),
        label = paste(g$plan, case$table)
      )
    }
  }
})

test_that("the float64 golden plans and zutable's plans are the same queries", {
  goldens <- lapply(golden_files("float64"), read_golden)
  plans <- golden_plans$float64
  expect_setequal(vapply(goldens, `[[`, "", "plan"), names(plans))
  for (g in goldens) {
    expect_identical(golden_query(plans[[g$plan]]), g$query, label = g$plan)
  }
})

test_that("zutable's local executor gives the model's rows on every float64 case", {
  compared <- 0L
  for (path in golden_files("float64")) {
    g <- read_golden(path)
    plan <- golden_plans$float64[[g$plan]]
    for (case in g$cases) {
      columns <- golden_columns("float64", g$plan, case, "local")
      if (is.null(columns)) {
        next
      }
      run <- golden_run("local", plan, case)
      d <- suppressMessages(golden_outcome_diff("local", run, case, columns))
      expect(
        length(d) == 0L,
        sprintf(
          "%s %s differs from the Lean model:\n%s",
          g$plan,
          case$table,
          paste(d, collapse = "\n")
        )
      )
      compared <- compared + 1L
    }
  }
  # Every case but those a known zutable issue covers whole.
  expect_identical(compared, golden_case_count("float64", "local"))
})

test_that("the float64 inputs hold NaN, both infinities, -0 and NA", {
  # What the model's NaN rules (zutable D47) are tested on: every special
  # value occurs among the inputs of the comparison and aggregate plans.
  for (plan in c("eq", "lt", "by_x", "min_max", "count")) {
    g <- read_golden(golden_path("float64", paste0(plan, ".txt")))
    x <- unlist(lapply(g$cases, function(case) case$input$x$columns$x))
    expect_true(any(is.nan(x)), label = plan)
    expect_true(any(is.na(x) & !is.nan(x)), label = plan)
    expect_true(any(x %in% Inf) && any(x %in% -Inf), label = plan)
    expect_true(any(x %in% 0 & 1 / x < 0), label = plan)
  }
})

test_that("a float64 key groups NaN together, -0 with 0, and NA apart", {
  case <- golden_case("float64", "by_x", "grid")
  x <- case$expected$columns$x
  # One group per key as zutable groups them: a NaN, a zero, an NA.
  expect_identical(sum(is.nan(x)), 1L)
  expect_identical(sum(x %in% 0), 1L)
  expect_identical(sum(is.na(x) & !is.nan(x)), 1L)
  expect_golden(
    golden_plans$float64$by_x(golden_table(case$input$x)),
    case$expected
  )
})
