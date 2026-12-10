# Skips a test that needs a Lean toolchain: one zuproof's own lookup finds
# (design D14: the option and variables naming an elan home, the PATH,
# ~/.elan, the elan install_elan() installed), so the tests run wherever
# check() would. With ZUPROOF_LEAN_REQUIRED=true (lean.yaml, the platform
# legs) a missing toolchain fails the test instead, so a CI step meant to
# run the Lean tests cannot pass by skipping.
skip_if_no_lean <- function() {
  if (is.null(lean_toolchain())) {
    if (identical(Sys.getenv("ZUPROOF_LEAN_REQUIRED"), "true")) {
      testthat::fail("no Lean toolchain (`lake`) found")
    }
    testthat::skip("no Lean toolchain (`lake`) found")
  }
  invisible(TRUE)
}

# No toolchain anywhere zuproof looks, until the calling test ends: every
# place of design D14 emptied or pointed at an empty directory.
local_no_toolchain <- function(env = parent.frame()) {
  empty <- withr::local_tempdir(.local_envir = env)
  withr::local_options(zuproof.elan_home = NULL, .local_envir = env)
  withr::local_envvar(
    ZUPROOF_ELAN_HOME = NA,
    ELAN_HOME = NA,
    PATH = "",
    HOME = empty,
    USERPROFILE = empty,
    R_USER_CACHE_DIR = empty,
    .local_envir = env
  )
  invisible(empty)
}

# A fake `lake` in `dir`/bin (lake.exe on Windows): a file the lookup finds,
# never run.
fake_lake <- function(dir) {
  bin <- file.path(dir, "bin")
  dir.create(bin, recursive = TRUE, showWarnings = FALSE)
  lake <- file.path(bin, if (is_windows()) "lake.exe" else "lake")
  writeLines("#!/bin/sh", lake)
  Sys.chmod(lake, "0755")
  lake
}

# A stand-in for lake that records what it was given: its arguments, one
# per line, its working directory and the two variables check() sets.
recording_lake <- function(dir) {
  if (is_windows()) {
    lake <- file.path(dir, "lake.cmd")
    writeLines(
      c(
        "@echo off",
        ":loop",
        "if \"%~1\"==\"\" goto done",
        "echo arg:%~1",
        "shift",
        "goto loop",
        ":done",
        "echo cwd:%CD%",
        "echo ELAN_HOME:%ELAN_HOME%",
        "echo LAKE_CACHE_DIR:%LAKE_CACHE_DIR%"
      ),
      lake
    )
  } else {
    lake <- file.path(dir, "lake")
    writeLines(
      c(
        "#!/bin/sh",
        "for a in \"$@\"; do echo \"arg:$a\"; done",
        "echo \"cwd:$(pwd)\"",
        "echo \"ELAN_HOME:${ELAN_HOME-unset}\"",
        "echo \"LAKE_CACHE_DIR:${LAKE_CACHE_DIR-unset}\"",
        "exit 3"
      ),
      lake
    )
    Sys.chmod(lake, "0755")
  }
  lake
}
