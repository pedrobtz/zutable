# The suite runs shuffled, with its seed printed and replayable, wherever CI
# runs it: tests/testthat.R is what R CMD check and covr run, and
# tools/ci-run-tests.R is what a person runs.
test_that("tests/testthat.R shuffles the suite and prints a replayable seed", {
  code <- paste(readLines(test_path("..", "testthat.R")), collapse = "\n")
  expect_match(code, "shuffle = TRUE", fixed = TRUE)
  expect_match(code, "ZUPROOF_TEST_SEED", fixed = TRUE)
  expect_match(code, "test order seed:", fixed = TRUE)
})

test_that("tools/ci-run-tests.R runs tests/testthat.R from the package root", {
  code <- paste(readLines(root_file("tools", "ci-run-tests.R")), collapse = "\n")
  expect_match(code, "tests/testthat.R", fixed = TRUE)
})
