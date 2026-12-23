# The Lean model against zutable's local executor (design §7), on every
# vocabulary golden case: the rows lean/GenGolden.lean computed with the
# model, or the value error it says zutable raises, compared with what
# zutable does for the same query. Disagreements zutable's design decides
# against zutable are in helper-golden-known.R, each with its own test.

test_that("each vocab golden file records its plan, seed, Lean version and entries", {
  files <- golden_files("vocab")
  expect_gt(length(files), 0L)
  for (path in files) {
    g <- read_golden(path)
    expect_identical(g$format, 1L, label = basename(path))
    expect_identical(paste0(g$plan, ".txt"), basename(path))
    expect_type(g$seed, "integer")
    expect_match(g$lean, "^[0-9]+\\.[0-9]+\\.[0-9]+", label = basename(path))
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

test_that("the vocab golden plans and zutable's plans are the same queries", {
  goldens <- lapply(golden_files("vocab"), read_golden)
  plans <- golden_plans$vocab
  expect_setequal(vapply(goldens, `[[`, "", "plan"), names(plans))
  for (g in goldens) {
    expect_identical(golden_query(plans[[g$plan]]), g$query, label = g$plan)
  }
})

test_that("zutable's local executor gives the model's rows on every vocab case", {
  compared <- 0L
  for (path in golden_files("vocab")) {
    g <- read_golden(path)
    plan <- golden_plans$vocab[[g$plan]]
    for (case in g$cases) {
      columns <- golden_columns("vocab", g$plan, case, "local")
      if (is.null(columns)) {
        next
      }
      run <- golden_run("local", plan, case)
      d <- golden_outcome_diff("local", run, case, columns)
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
  expect_identical(compared, golden_case_count("vocab", "local"))
})

for (k in Filter(function(k) "local" %in% k$engines, golden_known)) {
  local({
    k <- k
    test_that(sprintf("known: zutable#%d on the local executor", k$issue), {
      expect_known_disagreement(k, "local")
    })
  })
}

test_that("int32 overflow errors at +-2147483647 +- 1 in the model and in zutable", {
  limit <- 2147483647L
  # The model's result at limit - 1 and limit, and no result past it.
  straddle <- list(
    max_minus_1 = limit - 1L,
    max = limit,
    max_plus_1 = "int32_overflow",
    min_plus_1 = -limit + 1L,
    min = -limit,
    min_minus_1 = "int32_overflow"
  )
  for (plan_name in c("add", "sub", "mul")) {
    for (table in names(straddle)) {
      case <- golden_case("vocab", plan_name, table)
      want <- straddle[[table]]
      label <- paste(plan_name, table)
      if (is.character(want)) {
        expect_identical(case$error, want, label = label)
        expect_error(
          golden_plans$vocab[[plan_name]](golden_table(case$input$x)),
          class = "zutable_value_error",
          label = label
        )
      } else {
        expect_identical(case$expected$columns$r, want, label = label)
        expect_golden(
          golden_plans$vocab[[plan_name]](golden_table(case$input$x)),
          case$expected,
          label = label
        )
      }
    }
  }
  # date - date: the days between two dates, an int32, the same limit.
  for (table in names(straddle)) {
    case <- golden_case("vocab", "date_arith", table)
    want <- straddle[[table]]
    if (is.character(want)) {
      expect_identical(case$error, want, label = table)
      expect_error(
        golden_plans$vocab$date_arith(golden_table(case$input$x)),
        class = "zutable_value_error",
        label = table
      )
    } else {
      expect_identical(case$expected$columns$n, want, label = table)
      expect_golden(
        golden_plans$vocab$date_arith(golden_table(case$input$x)),
        case$expected,
        label = table
      )
    }
  }
  # round(x, -1): the largest and smallest multiples of ten in the range
  # (a tie, to even), and the next ones past it.
  rounded <- list(
    max = limit - 7L,
    max_plus_1 = "int32_overflow",
    min = -limit + 7L,
    min_minus_1 = "int32_overflow"
  )
  for (table in names(rounded)) {
    case <- golden_case("vocab", "round", table)
    want <- rounded[[table]]
    if (is.character(want)) {
      expect_identical(case$error, want, label = table)
      expect_error(
        golden_plans$vocab$round(golden_table(case$input$x)),
        class = "zutable_value_error",
        label = table
      )
    } else {
      expect_identical(case$expected$columns$r2, want, label = table)
      expect_golden(
        golden_plans$vocab$round(golden_table(case$input$x)),
        case$expected,
        label = table
      )
    }
  }
  # cast() from text: the same limit.
  text <- list(
    max = limit,
    max_plus_1 = "cast",
    min = -limit,
    min_minus_1 = "cast"
  )
  for (table in names(text)) {
    case <- golden_case("vocab", "cast_string_int32", table)
    want <- text[[table]]
    result <- tryCatch(
      golden_plans$vocab$cast_string_int32(golden_table(case$input$x)),
      zutable_value_error = function(e) "cast"
    )
    if (is.character(want)) {
      expect_identical(case$error, want, label = table)
      expect_identical(result, "cast", label = table)
    } else {
      expect_identical(case$expected$columns$r, want, label = table)
      expect_identical(result$r, want, label = table)
    }
  }
})

test_that("a date leaves zutable's range at +-(2^31 - 2) days, in the model and in zutable (#36)", {
  limit <- 2147483646
  # Each plan, the case, the column and its value in days, or the failure
  # where the model has no result and zutable raises a value error.
  straddle <- list(
    list("date_arith", "date_max_minus_1", "p", limit - 1),
    list("date_arith", "date_max", "p", limit),
    list("date_arith", "date_max", "q", limit),
    list("date_arith", "date_max_plus_1", NULL, "date_range"),
    list("date_arith", "date_min_plus_1", "m", -limit + 1),
    list("date_arith", "date_min", "m", -limit),
    list("date_arith", "date_min_minus_1", NULL, "date_range"),
    # The first day of the earliest whole year, quarter, month and week,
    # and the day before it, whose year, quarter, month or week starts
    # before the earliest date.
    list("date_trunc_year", "min", "r", -2147483456),
    list("date_trunc_year", "min_minus_1", NULL, "date_range"),
    list("date_trunc_quarter", "min", "r", -2147483640),
    list("date_trunc_quarter", "min_minus_1", NULL, "date_range"),
    list("date_trunc_month", "min", "r", -2147483640),
    list("date_trunc_month", "min_minus_1", NULL, "date_range"),
    list("date_trunc_week", "min", "r", -2147483642),
    list("date_trunc_week", "min_minus_1", NULL, "date_range"),
    # At the limits themselves: the earliest date's year starts before it.
    list("date_trunc", "max", "dd", limit),
    list("date_trunc", "min", NULL, "date_range"),
    list("date_parts", "max", "y", 5881580L),
    list("date_parts", "min", "y", -5877641L),
    list("cast_date", "max", "rs", "+5881580-07-10"),
    list("cast_date", "min", "rs", "-5877641-06-25")
  )
  for (row in straddle) {
    plan_name <- row[[1L]]
    table <- row[[2L]]
    column <- row[[3L]]
    want <- row[[4L]]
    label <- paste(plan_name, table, column)
    case <- golden_case("vocab", plan_name, table)
    plan <- golden_plans$vocab[[plan_name]]
    if (is.null(column)) {
      expect_identical(case$error, want, label = label)
      expect_error(
        plan(golden_table(case$input$x)),
        class = "zutable_value_error",
        label = label
      )
      next
    }
    got <- case$expected$columns[[column]]
    if (inherits(got, "Date") || is.double(want)) {
      got <- unclass(got)
    }
    expect_identical(got, want, label = label)
    expect_golden(
      plan(golden_table(case$input$x)),
      case$expected,
      label = label
    )
  }
})
