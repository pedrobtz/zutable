# Skips a test that needs a Lean toolchain: one zuproof's own lookup finds
# (design D14: the option and variables naming an elan home, the PATH,
# ~/.elan, the elan install_elan() installed), so the tests run wherever
# proof_check() would. With ZUTABLE_LEAN_REQUIRED=true (lean.yaml, the platform
# legs) a missing toolchain fails the test instead, so a CI step meant to
# run the Lean tests cannot pass by skipping.
skip_if_no_lean <- function() {
  if (is.null(lean_toolchain())) {
    if (identical(Sys.getenv("ZUTABLE_LEAN_REQUIRED"), "true")) {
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
  withr::local_options(zutable.elan_home = NULL, .local_envir = env)
  withr::local_envvar(
    ZUTABLE_ELAN_HOME = NA,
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
# per line, its working directory and the two variables proof_check() sets.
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

# A stand-in for lake that runs past a time limit (zuproof#22): given the
# arguments `<seconds> <marker> <status>`, it prints "started", runs a child
# process that sleeps `seconds` and then writes the file `marker`, prints
# "finished" and exits with `status`. A marker missing after the sleep
# means the child was stopped with lake, so nothing was left running.
sleeping_lake <- function(dir) {
  if (is_windows()) {
    lake <- file.path(dir, "lake.cmd")
    writeLines(
      c(
        "@echo off",
        "echo started",
        # ping waits a second between its n echoes: a sleep that starts at
        # once, as PowerShell does not. %~ drops the quotes shQuote() adds.
        "set /a n=%~1+1",
        "set \"m=%~2\"",
        "set \"m=%m:/=\\%\"",
        "cmd /c \"ping -n %n% 127.0.0.1 >nul & echo late>\"%m%\"\"",
        "echo finished",
        "exit /b %~3"
      ),
      lake
    )
  } else {
    lake <- file.path(dir, "lake")
    writeLines(
      c(
        "#!/bin/sh",
        "echo started",
        "sh -c \"sleep $1; echo late > '$2'\"",
        "echo finished",
        "exit \"$3\""
      ),
      lake
    )
    Sys.chmod(lake, "0755")
  }
  lake
}

# A stand-in for lake that proof_check() runs (zuproof#22), in `dir`/bin where the
# option zutable.elan_home finds it: per call, the first of `rules` whose
# name, a shell pattern, matches its arguments joined by spaces: a list of
# `sleep` (seconds), `output` (lines, printed as they are, quotes
# included) and `status`. Unix shells only.
scripted_lake <- function(dir, rules) {
  bin <- file.path(dir, "bin")
  dir.create(bin, recursive = TRUE, showWarnings = FALSE)
  arms <- unlist(lapply(names(rules), function(pattern) {
    rule <- rules[[pattern]]
    c(
      sprintf("  %s)", gsub(" ", "\\ ", pattern, fixed = TRUE)),
      if (!is.null(rule$sleep)) sprintf("    sleep %s", rule$sleep),
      if (length(rule$output)) {
        sprintf("    echo '%s'", gsub("'", "'\\''", rule$output, fixed = TRUE))
      },
      sprintf("    exit %d ;;", as.integer(rule$status %||% 0L))
    )
  }))
  lake <- file.path(bin, "lake")
  writeLines(
    c(
      "#!/bin/sh",
      "case \"$*\" in",
      arms,
      "  *)",
      "    echo \"unexpected: $*\"",
      "    exit 99 ;;",
      "esac"
    ),
    lake
  )
  Sys.chmod(lake, "0755")
  lake
}

# The lines zuproof_kernel prints for `answers`, a list named by request
# tag of list(status, axioms, the names' components, message).
kernel_says <- function(answers) {
  lines <- character()
  for (tag in names(answers)) {
    a <- answers[[tag]]
    for (ax in a$axioms) {
      lines <- c(
        lines,
        sprintf(
          "#zuproof axiom %s %s %s",
          tag,
          kernel_key(ax),
          kernel_hex(paste(ax, collapse = "."))
        )
      )
    }
    if (!is.null(a$message)) {
      lines <- c(
        lines,
        sprintf("#zuproof message %s %s", tag, kernel_hex(a$message))
      )
    }
    lines <- c(lines, sprintf("#zuproof end %s %s", tag, a$status))
  }
  c(lines, "#zuproof done")
}
