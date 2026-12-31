# The helpers that decide what the golden tests compare: a wrong one would
# turn a disagreement into a pass or a skip.

# Since the merge (#141) the emitter is zutable's own code, so a missing
# one is the regression the DuckDB goldens exist to catch: an error there,
# never a skip (#181).
test_that("duck_emitter() is zutable's emitter, and a missing one is an error (#181)", {
  expect_identical(duck_emitter(), zt_sql_expr)
  cnd <- tryCatch(
    duck_emitter("no_such_emitter"),
    skip = function(e) e,
    error = function(e) e
  )
  expect_false(inherits(cnd, "skip"))
  expect_s3_class(cnd, "error")
})

test_that("golden_columns() leaves out only what a known issue covers", {
  local_golden_known(fixture_known())
  grid <- golden_case("vocab", "math", "grid")
  all <- names(grid$expected$types)
  expect_identical(
    golden_columns("vocab", "math", grid, "local"),
    setdiff(all, "a")
  )
  # Another plan, another engine than the issue's, a case it does not name.
  nchar_grid <- golden_case("vocab", "nchar", "grid")
  expect_identical(golden_columns("vocab", "nchar", nchar_grid, "local"), "r")
  # `logic` has a column `a` too, which only `math`'s issue names.
  logic <- golden_case("vocab", "logic", "grid")
  expect_identical(
    golden_columns("vocab", "logic", logic, "local"),
    c("a", "o", "n")
  )
  cast <- golden_case("vocab", "cast_bool", "empty")
  expect_null(golden_columns("vocab", "cast_bool", cast, "local"))
  expect_identical(
    golden_columns("vocab", "cast_bool", cast, "duckdb"),
    names(cast$expected$types)
  )
  cast_grid <- golden_case("vocab", "cast_bool", "grid")
  expect_identical(
    golden_columns("vocab", "cast_bool", cast_grid, "local"),
    names(cast_grid$expected$types)
  )
})

test_that("a known issue that no longer differs fails its test, naming it", {
  local_golden_known(fixture_known())
  # zutable 0.1.0 fixed both: their tests fail, so the entries are removed.
  for (k in golden_known) {
    expect_identical(golden_known_differs(k, "local"), character())
    # A skip here would pass unseen: catch whichever condition it raises.
    cnd <- tryCatch(
      expect_known_disagreement(k, "local"),
      expectation = identity,
      skip = identity
    )
    expect_s3_class(cnd, "expectation_failure")
    expect_match(conditionMessage(cnd), sprintf("zutable#%d", k$issue))
  }
  # An entry on a case that does differ skips, naming the issue and case.
  wrong <- list(
    issue = 999L,
    what = "a fixture",
    set = "vocab",
    plans = "add",
    engines = "local",
    tables = "max_plus_1"
  )
  home <- environment(golden_known_for)
  real <- get("golden_outcome_diff", envir = home)
  assign("golden_outcome_diff", function(...) "differs", envir = home)
  withr::defer(assign("golden_outcome_diff", real, envir = home))
  cnd <- tryCatch(
    expect_known_disagreement(wrong, "local"),
    expectation = identity,
    skip = identity
  )
  expect_s3_class(cnd, "skip")
  expect_match(conditionMessage(cnd), "zutable#999", fixed = TRUE)
  expect_match(conditionMessage(cnd), "add max_plus_1", fixed = TRUE)
})

test_that("every known issue names plans and cases the goldens have", {
  # The entries in force, or the fixture's while there are none.
  if (!length(golden_known)) {
    local_golden_known(fixture_known())
  }
  expect_gt(length(golden_known), 0L)
  for (k in golden_known) {
    for (plan in k$plans) {
      g <- read_golden(golden_path(k$set, paste0(plan, ".txt")))
      tables <- vapply(g$cases, `[[`, "", "table")
      expect_true(all(k$tables %in% tables), label = paste(k$issue, plan))
      for (case in g$cases) {
        if (!is.null(case$expected)) {
          expect_true(
            all(k$columns %in% names(case$expected$types)),
            label = paste(k$issue, plan)
          )
        }
      }
    }
    expect_true(all(k$engines %in% c("local", "duckdb")), label = k$issue)
  }
})

test_that("golden_outcome_diff() fails a result where the model has none", {
  case <- golden_case("vocab", "add", "max_plus_1")
  expect_match(
    golden_outcome_diff("local", list(result = "x"), case),
    "no result"
  )
  expect_match(
    golden_outcome_diff("local", list(error = "simpleError"), case),
    "zutable_value_error"
  )
  expect_identical(
    golden_outcome_diff("local", list(error = "zutable_value_error"), case),
    character()
  )
  expect_identical(
    golden_outcome_diff("duckdb", list(error = "Conversion Error"), case),
    character()
  )
  ok <- golden_case("vocab", "add", "max")
  expect_match(
    golden_outcome_diff("duckdb", list(error = "boom"), ok),
    "raised boom"
  )
})
