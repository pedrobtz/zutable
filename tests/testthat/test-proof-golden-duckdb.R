# The Lean model against zutable's DuckDB emitter (design §7): the same
# golden plans, core and vocab, through zutable's SQL spelling of each
# expression (helper-duckdb.R) on DuckDB, compared with the model's rows.
# Disagreements zutable's design decides against zutable are in
# helper-golden-known.R, each with its own test. Needs duckdb and DBI
# (Suggests); without them the tests skip.

test_that("DuckDB gives the model's rows on every golden case", {
  skip_if_no_duckdb()
  emit <- duck_emitter()
  con <- proof_duck_connect()
  for (set in c("core", "vocab", "float64")) {
    compared <- 0L
    for (path in golden_files(set)) {
      g <- read_golden(path)
      plan <- golden_plans[[set]][[g$plan]]
      for (case in g$cases) {
        columns <- golden_columns(set, g$plan, case, "duckdb")
        if (is.null(columns)) {
          next
        }
        run <- golden_run("duckdb", plan, case, con, emit)
        d <- golden_outcome_diff("duckdb", run, case, columns)
        expect(
          length(d) == 0L,
          sprintf(
            "%s %s on DuckDB differs from the Lean model:\n%s\n%s",
            g$plan,
            case$table,
            paste(d, collapse = "\n"),
            run$sql
          )
        )
        compared <- compared + 1L
      }
    }
    # Every case but those a known zutable issue covers whole.
    expect_identical(compared, golden_case_count(set, "duckdb"), label = set)
  }
})

for (k in Filter(function(k) "duckdb" %in% k$engines, golden_known)) {
  local({
    k <- k
    test_that(
      sprintf(
        "known: zutable#%d on DuckDB (%s)",
        k$issue,
        paste(k$plans, collapse = ", ")
      ),
      {
        skip_if_no_duckdb()
        emit <- duck_emitter()
        con <- proof_duck_connect()
        expect_known_disagreement(k, "duckdb", con, emit)
      }
    )
  })
}

test_that("duck_plan_sql() keeps zutable's row order: input order, groups by first row", {
  skip_if_no_duckdb()
  emit <- duck_emitter()
  con <- proof_duck_connect()
  case <- golden_case("core", "sum_count_by_g", "duplicate_keys")
  run <- golden_run("duckdb", golden_plans$core$sum_count_by_g, case, con, emit)
  # The keys in order of first appearance, NA one group: a, b, NA, c.
  expect_identical(run$result$g, c("a", "b", NA, "c"))
  expect_match(run$sql, "GROUP BY", fixed = TRUE)
  expect_match(run$sql, 'ORDER BY ".zt_row"', fixed = TRUE)
})
