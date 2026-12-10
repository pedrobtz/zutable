test_that("skip_if_no_lean() skips when lake is not on the PATH", {
  withr::local_envvar(PATH = "")
  expect_condition(skip_if_no_lean(), class = "skip")
})

test_that("skip_if_no_lean() does not skip when lake is on the PATH", {
  skip_on_os("windows")
  bin <- withr::local_tempdir()
  lake <- file.path(bin, "lake")
  writeLines("#!/bin/sh", lake)
  Sys.chmod(lake, "0755")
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
