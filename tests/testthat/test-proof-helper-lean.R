test_that("skip_if_no_lean() skips when no toolchain is found anywhere", {
  local_no_toolchain()
  # As outside the CI steps that require Lean.
  withr::local_envvar(ZUPROOF_LEAN_REQUIRED = NA)
  expect_condition(skip_if_no_lean(), class = "skip")
})

test_that("skip_if_no_lean() fails instead under ZUPROOF_LEAN_REQUIRED", {
  local_no_toolchain()
  withr::local_envvar(ZUPROOF_LEAN_REQUIRED = "true")
  # It fails, then skips the rest of the test.
  expect_failure(tryCatch(skip_if_no_lean(), skip = function(cnd) NULL))
})

test_that("skip_if_no_lean() does not skip when lake is on the PATH", {
  skip_on_os("windows")
  local_no_toolchain()
  bin <- dirname(fake_lake(withr::local_tempdir()))
  withr::local_envvar(PATH = bin)
  outcome <- tryCatch(
    {
      skip_if_no_lean()
      "ran"
    },
    skip = function(cnd) "skipped"
  )
  expect_identical(outcome, "ran")
})

test_that("skip_if_no_lean() does not skip for an elan home zuproof is given", {
  local_no_toolchain()
  home <- withr::local_tempdir()
  fake_lake(home)
  withr::local_envvar(ZUPROOF_ELAN_HOME = home)
  outcome <- tryCatch(
    {
      skip_if_no_lean()
      "ran"
    },
    skip = function(cnd) "skipped"
  )
  expect_identical(outcome, "ran")
})
