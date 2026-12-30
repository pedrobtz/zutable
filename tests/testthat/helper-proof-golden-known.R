# Disagreements between the Lean model and a zutable executor that
# zutable's design decides against zutable (design D4, §7), each filed in
# pedrobtz/zutable. The golden tests leave these out of their comparison,
# and test-golden-vocab.R and test-golden-duckdb.R give each its own test,
# which skips naming the issue while the disagreement lasts and fails once
# it is gone, so the entry is removed with the fix.
#
# An entry names its issue, what differs (`what`), its set and plans, the
# engines ("local", "duckdb") that disagree, and either the columns
# (compared everywhere else) or the cases (tables) it covers; NULL means
# all. For example:
#
#   list(issue = 117L, what = "abs() of an int32 returns its argument",
#        set = "vocab", plans = "math", engines = c("local", "duckdb"),
#        columns = "a")
#
# Empty since zutable 0.1.0 fixed every one filed (zutable#117 to zutable#121,
# zutable#127); the mechanism stays for the next.
golden_known <- list()

# DuckDB 2.0.0's round_even() rounds the scaled double, 2.675 to 2.68 where
# R and the model give 2.67; 2.0.1 agrees with R. The UBSan legs' cached
# library held 2.0.0 (#148).
if (
  requireNamespace("duckdb", quietly = TRUE) &&
    utils::packageVersion("duckdb") < "2.0.1"
) {
  golden_known <- list(list(
    issue = 149L,
    what = "round() of a float64 on DuckDB 2.0.0 is not R's round()",
    set = "float64",
    plans = "round",
    engines = "duckdb",
    columns = "r2"
  ))
}

# Replaces golden_known until the calling test ends: the helpers' own
# tests use entries of their own, whatever zutable has fixed.
local_golden_known <- function(entries, env = parent.frame()) {
  home <- environment(golden_known_for)
  old <- get("golden_known", envir = home)
  assign("golden_known", entries, envir = home)
  withr::defer(assign("golden_known", old, envir = home), envir = env)
}

# For the helpers' own tests (test-helper-golden-known.R), two entries as zutable#117 and zutable#119 were filed: columns on two engines,
# and whole cases on one.
fixture_known <- function() {
  list(
    list(
      issue = 117L,
      what = "abs() of an int32 returns its argument",
      set = "vocab",
      plans = "math",
      engines = c("local", "duckdb"),
      columns = "a"
    ),
    list(
      issue = 119L,
      what = "cast(bool, string) of no values gives a logical vector",
      set = "vocab",
      plans = "cast_bool",
      engines = "local",
      tables = c("empty", "single_na")
    )
  )
}

# The known entries that cover a case on an engine.
golden_known_for <- function(set, plan, table, engine) {
  Filter(
    function(k) {
      identical(k$set, set) &&
        plan %in% k$plans &&
        engine %in% k$engines &&
        (is.null(k$tables) || table %in% k$tables)
    },
    golden_known
  )
}

# The columns of a case a golden test compares on an engine: NULL when a
# known entry covers the whole case.
golden_columns <- function(set, plan, case, engine) {
  all <- if (is.null(case$expected)) character() else names(case$expected$types)
  known <- golden_known_for(set, plan, case$table, engine)
  if (any(vapply(known, function(k) is.null(k$columns), NA))) {
    return(NULL)
  }
  setdiff(all, unlist(lapply(known, `[[`, "columns")))
}

# Runs a golden case on an engine: list(result) or list(error), where
# error is the condition's class (local) or message (duckdb). The case's
# inputs are the plan's arguments, by name (x, and y for a join). zutable
# raises no warning of its own; base R's arithmetic inside its vocabulary
# does (`^` on (-Inf)^1e300, its fmod losing the exponent's parity) and
# still gives the value the model has, which is what is compared, so a
# base R warning (simpleWarning) is muffled and any other let through.
golden_run <- function(engine, plan, case, con = NULL, emit = NULL) {
  if (identical(engine, "duckdb")) {
    return(duck_run(con, plan, case, emit))
  }
  tryCatch(
    withCallingHandlers(
      list(result = do.call(plan, lapply(case$input, golden_table))),
      warning = function(w) {
        if (identical(class(w)[[1L]], "simpleWarning")) {
          invokeRestart("muffleWarning")
        }
      }
    ),
    error = function(e) list(error = class(e)[[1L]])
  )
}

# The class of the error zutable raises where the model has no result:
# a join's `multiple = "error"` matching several rows, or a value error.
golden_error_class <- function(failure) {
  if (identical(failure, "multiple")) {
    "zutable_multiple_error"
  } else {
    "zutable_value_error"
  }
}

# How an engine's outcome differs from the golden case on `columns`, one
# line each; character() when it agrees. Where the model has no result
# (zutable raises a value error, or a join's multiple error), the local
# executor must raise that error's class and DuckDB an error.
golden_outcome_diff <- function(engine, run, case, columns = NULL) {
  if (!is.null(case$error)) {
    if (is.null(run$error)) {
      return(sprintf(
        "the model has no result (%s); %s returned one",
        case$error,
        engine
      ))
    }
    want <- golden_error_class(case$error)
    if (identical(engine, "local") && !identical(run$error, want)) {
      return(sprintf("expected %s, got %s", want, run$error))
    }
    return(character())
  }
  if (!is.null(run$error)) {
    return(sprintf("%s raised %s", engine, run$error))
  }
  columns <- columns %||% names(case$expected$types)
  d <- tryCatch(
    if (identical(engine, "local")) {
      golden_diff(run$result, case$expected, columns = columns)
    } else {
      golden_diff_values(as.list(run$result), case$expected, columns = columns)
    },
    error = function(e) conditionMessage(e)
  )
  # float64 within the tolerance is reported, as expect_golden() does.
  inexact <- attr(d, "inexact")
  if (length(inexact)) {
    message(
      engine,
      ": float64 within tolerance\n",
      paste(inexact, collapse = "\n")
    )
  }
  as.vector(d)
}

`%||%` <- function(x, y) if (is.null(x)) y else x

# For a known entry on an engine: the cases it covers whose outcome still
# differs from the model on its columns.
golden_known_differs <- function(k, engine, con = NULL, emit = NULL) {
  out <- character()
  for (plan_name in k$plans) {
    g <- read_golden(golden_path(k$set, paste0(plan_name, ".txt")))
    plan <- golden_plans[[k$set]][[plan_name]]
    for (case in g$cases) {
      if (!is.null(k$tables) && !case$table %in% k$tables) {
        next
      }
      run <- golden_run(engine, plan, case, con, emit)
      d <- golden_outcome_diff(engine, run, case, k$columns)
      if (length(d)) out <- c(out, paste(plan_name, case$table))
    }
  }
  out
}

# The test of a known entry: skips naming the zutable issue while the
# disagreement lasts, fails once it is gone.
expect_known_disagreement <- function(k, engine, con = NULL, emit = NULL) {
  differs <- golden_known_differs(k, engine, con, emit)
  if (!length(differs)) {
    testthat::fail(sprintf(
      paste(
        "pedrobtz/zutable#%d (%s) no longer differs on %s: remove it from",
        "golden_known (helper-golden-known.R)"
      ),
      k$issue,
      k$what,
      engine
    ))
    return(invisible(FALSE))
  }
  testthat::skip(sprintf(
    "zutable#%d: %s (%s: %s)",
    k$issue,
    k$what,
    engine,
    paste(differs, collapse = ", ")
  ))
}

# The number of cases of a set a golden test compares on an engine: all,
# less those a known entry covers whole.
golden_case_count <- function(set, engine) {
  n <- 0L
  for (path in golden_files(set)) {
    g <- read_golden(path)
    for (case in g$cases) {
      if (!is.null(golden_columns(set, g$plan, case, engine))) n <- n + 1L
    }
  }
  n
}

# Every golden of a set run on an engine and compared with the Lean model's
# rows or error; returns how many cases were compared.
golden_compare_set <- function(set, engine, con = NULL, emit = NULL) {
  compared <- 0L
  for (path in golden_files(set)) {
    g <- read_golden(path)
    plan <- golden_plans[[set]][[g$plan]]
    for (case in g$cases) {
      columns <- golden_columns(set, g$plan, case, engine)
      if (is.null(columns)) {
        next
      }
      run <- golden_run(engine, plan, case, con, emit)
      d <- suppressMessages(golden_outcome_diff(engine, run, case, columns))
      expect(
        length(d) == 0L,
        sprintf(
          "%s %s on %s differs from the Lean model:\n%s\n%s",
          g$plan,
          case$table,
          engine,
          paste(d, collapse = "\n"),
          run$sql %||% ""
        )
      )
      compared <- compared + 1L
    }
  }
  # Every case but those a known zutable issue covers whole.
  expect_identical(compared, golden_case_count(set, engine))
  compared
}
