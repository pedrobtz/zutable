# The Lean model against zutable's local executor (design §7), on every
# Stage 1 golden case: the rows lean/GenGolden.lean computed with the model,
# compared row for row with what zutable returns for the same query.

test_that("each core golden file records its plan, seed and Lean version", {
  files <- golden_files("core")
  expect_gt(length(files), 0L)
  for (path in files) {
    g <- read_golden(path)
    expect_identical(g$format, 1L, label = basename(path))
    expect_identical(paste0(g$plan, ".txt"), basename(path))
    expect_type(g$seed, "integer")
    expect_match(g$lean, "^[0-9]+\\.[0-9]+\\.[0-9]+", label = basename(path))
    expect_gt(length(g$cases), 0L)
  }
})

test_that("the core golden plans and zutable's plans are the same queries", {
  goldens <- lapply(golden_files("core"), read_golden)
  plans <- golden_plans$core
  expect_setequal(vapply(goldens, `[[`, "", "plan"), names(plans))
  for (g in goldens) {
    expect_identical(golden_query(plans[[g$plan]]), g$query, label = g$plan)
  }
})

test_that("zutable's local executor gives the model's rows on every core case", {
  for (path in golden_files("core")) {
    g <- read_golden(path)
    plan <- golden_plans$core[[g$plan]]
    for (case in g$cases) {
      x <- golden_table(case$input$x)
      expect_golden(plan(x), case$expected, label = paste(g$plan, case$table))
    }
  }
})
