# The suite runs shuffled, with its seed printed and replayable, wherever CI
# runs it: tests/testthat.R is what R CMD check and covr run, and
# tools/ci-run-tests.R is what a person runs. Both are zutable's since
# zuproof merged into it (#141): ZUTABLE_TEST_SEED replays an order, and
# the runner shuffles itself rather than sourcing tests/testthat.R.
test_that("tests/testthat.R shuffles the suite and prints a replayable seed", {
  code <- paste(readLines(test_path("..", "testthat.R")), collapse = "\n")
  expect_match(code, "shuffle = TRUE", fixed = TRUE)
  expect_match(code, "ZUTABLE_TEST_SEED", fixed = TRUE)
  expect_match(code, "test order seed:", fixed = TRUE)
})

test_that("tools/ci-run-tests.R shuffles the suite and prints a replayable seed", {
  code <- paste(readLines(root_file("tools", "ci-run-tests.R")), collapse = "\n")
  expect_match(code, "shuffle = TRUE", fixed = TRUE)
  expect_match(code, "ZUTABLE_TEST_SEED", fixed = TRUE)
  expect_match(code, "test order seed:", fixed = TRUE)
})

# The Lean tests run only where Lean is: lean.yaml's three parts on every
# pull request, and tools/ci/lean-tests.R on the platform legs. Neither
# shuffled, so the Lean-dependent tests had never run in a random order in
# CI (#166): they shuffle and print their seed like the two runners above.
test_that("the Lean test runs shuffle and print a replayable seed (#166)", {
  runs <- list(
    `lean.yaml` = root_file(".github", "workflows", "lean.yaml"),
    `lean-tests.R` = root_file("tools", "ci", "lean-tests.R")
  )
  for (name in names(runs)) {
    code <- paste(readLines(runs[[name]]), collapse = "\n")
    expect_match(code, "shuffle = TRUE", fixed = TRUE, info = name)
    expect_match(code, "ZUTABLE_TEST_SEED", fixed = TRUE, info = name)
    expect_match(code, "test order seed:", fixed = TRUE, info = name)
  }
})

# tools/ci/platform-lean.sh hands the platform legs' Lean tests the elan
# install_elan() just installed. It asks the package where that is, so the
# path cannot drift from install_elan()'s again: it named zuproof's cache
# after the cache moved to zutable's (#178), and every Lean platform leg
# would have stopped at lean-tests.R's check of the toolchain's source.
test_that("tools/ci/platform-lean.sh takes elan's home from the package (#178)", {
  code <- readLines(root_file("tools", "ci", "platform-lean.sh"))
  code <- code[!grepl("^\\s*#", code)]
  expect_false(any(grepl("zuproof", code, fixed = TRUE)))
  expect_true(any(grepl("zutable:::elan_dir()", code, fixed = TRUE)))
})
