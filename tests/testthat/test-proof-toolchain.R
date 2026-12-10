# Where check() finds Lean, and how it runs it (design §5.8, D14).

test_that("check() without a toolchain stops with a classed error; lean_source() works", {
  withr::defer(claims_clear())
  local_no_toolchain()
  q <- function(x) x[v > 0L, .(n = count())]
  s <- zutable::schema(v = int32)
  claim(q, "one row", all(n >= 0L))
  expect_null(lean_toolchain())
  expect_error(check(q, s), class = "zuproof_toolchain_error")
  expect_snapshot(check(q, s), error = TRUE)
  src <- lean_source(q, s)
  expect_s3_class(src, "zuproof_lean_source")
  expect_match(src, "def query", fixed = TRUE)
  # Nothing was written into the cache.
  expect_false(dir.exists(zuproof_cache()))
})

test_that("the lookup takes each place of D14 when the ones before it are absent", {
  local_no_toolchain()
  root <- withr::local_tempdir()
  home <- function(name) file.path(root, name)
  lakes <- list(
    option = fake_lake(home("option")),
    zuproof_env = fake_lake(home("zuproof env")),
    elan_env = fake_lake(home("elan env")),
    path = fake_lake(home("path")),
    user = fake_lake(file.path(home("user"), ".elan")),
    cache = fake_lake(file.path(home("cache"), "R", "zuproof", "elan"))
  )
  # On the PATH, lake is looked up by name; Windows wants lake.exe there.
  path_found <- !is_windows()
  withr::local_options(zuproof.elan_home = home("option"))
  withr::local_envvar(
    ZUPROOF_ELAN_HOME = home("zuproof env"),
    ELAN_HOME = home("elan env"),
    PATH = dirname(lakes$path),
    HOME = home("user"),
    USERPROFILE = home("user"),
    R_USER_CACHE_DIR = home("cache")
  )
  found <- function() {
    tc <- lean_toolchain()
    c(source = tc$source, lake = normalizePath(tc$lake))
  }
  expect_identical(
    found(),
    c(source = "zuproof.elan_home", lake = normalizePath(lakes$option))
  )
  expect_identical(lean_toolchain()$elan_home, home("option"))
  withr::local_options(zuproof.elan_home = NULL)
  expect_identical(
    found(),
    c(source = "ZUPROOF_ELAN_HOME", lake = normalizePath(lakes$zuproof_env))
  )
  withr::local_envvar(ZUPROOF_ELAN_HOME = NA)
  expect_identical(found(), c(source = "ELAN_HOME", lake = normalizePath(lakes$elan_env)))
  withr::local_envvar(ELAN_HOME = NA)
  if (path_found) {
    expect_identical(found(), c(source = "PATH", lake = normalizePath(lakes$path)))
    expect_identical(lean_toolchain()$elan_home, NA_character_)
  }
  withr::local_envvar(PATH = "")
  expect_identical(found(), c(source = "~/.elan", lake = normalizePath(lakes$user)))
  dir.create(home("nowhere"))
  withr::local_envvar(HOME = home("nowhere"), USERPROFILE = home("nowhere"))
  expect_identical(
    found(),
    c(source = "install_elan()", lake = normalizePath(lakes$cache))
  )
  withr::local_envvar(R_USER_CACHE_DIR = home("nowhere"))
  expect_null(lean_toolchain())
})

test_that("an elan home without lake, or an empty setting, is passed over", {
  local_no_toolchain()
  empty <- withr::local_tempdir()
  withr::local_options(zuproof.elan_home = empty)
  withr::local_envvar(ZUPROOF_ELAN_HOME = "", ELAN_HOME = empty)
  expect_null(lean_toolchain())
  withr::local_options(zuproof.elan_home = c("a", "b"))
  expect_null(lean_toolchain())
  withr::local_options(zuproof.elan_home = NA_character_)
  expect_null(lean_toolchain())
})

test_that("the Lean release check() asks for is the one lean/ pins", {
  pin <- readLines(root_file("lean", "lean-toolchain"))
  expect_identical(pin, lean_toolchain_pin)
})

test_that("local_envvars() sets and unsets until its caller returns", {
  withr::local_envvar(ZUPROOF_TEST_A = "old", ZUPROOF_TEST_B = NA)
  f <- function() {
    local_envvars(c(ZUPROOF_TEST_A = "new", ZUPROOF_TEST_B = "set"))
    Sys.getenv(c("ZUPROOF_TEST_A", "ZUPROOF_TEST_B"))
  }
  expect_identical(unname(f()), c("new", "set"))
  expect_identical(Sys.getenv("ZUPROOF_TEST_A"), "old")
  expect_identical(Sys.getenv("ZUPROOF_TEST_B", unset = NA), NA_character_)
  g <- function() {
    local_envvars(c(ZUPROOF_TEST_A = NA))
    stop("unwound")
  }
  expect_error(g(), "unwound")
  expect_identical(Sys.getenv("ZUPROOF_TEST_A"), "old")
})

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

test_that("lake_run() gives lake its arguments, directory and variables as they are", {
  # A path with a space, and beyond ASCII where the session can spell it
  # (not through cmd.exe's echo, which prints in the console's code page:
  # on Windows the Lean test below runs in such a directory instead).
  utf8 <- isTRUE(l10n_info()[["UTF-8"]]) && !is_windows()
  wd <- getwd()
  root <- withr::local_tempdir(pattern = if (utf8) "lake r\u00e9" else "lake r")
  bin <- file.path(root, "bin dir")
  project <- file.path(root, if (utf8) "proj \u00e9t\u00e9" else "proj dir")
  dir.create(bin)
  dir.create(project)
  lake <- recording_lake(bin)
  cache <- file.path(root, "cache")
  withr::local_envvar(R_USER_CACHE_DIR = cache, ELAN_HOME = "before")
  elan <- file.path(root, if (utf8) "elan \u00e9" else "elan home")
  tc <- list(lake = lake, elan_home = elan, source = "test")
  args <- c("lean", "Checks/Q1/Test1.lean", "a b", if (utf8) "\u00e9")
  res <- lake_run(tc, project, args)
  out <- res$output
  if (!is_windows()) {
    expect_identical(res$status, 3L)
  }
  expect_identical(sub("^arg:", "", grep("^arg:", out, value = TRUE)), args)
  cwd <- sub("^cwd:", "", grep("^cwd:", out, value = TRUE))
  expect_identical(normalizePath(cwd), normalizePath(project))
  expect_identical(
    normalizePath(sub("^ELAN_HOME:", "", grep("^ELAN_HOME:", out, value = TRUE)), mustWork = FALSE),
    normalizePath(elan, mustWork = FALSE)
  )
  expect_identical(
    normalizePath(sub("^LAKE_CACHE_DIR:", "", grep("^LAKE_CACHE_DIR:", out, value = TRUE)), mustWork = FALSE),
    normalizePath(file.path(zuproof_cache(), "lake"), mustWork = FALSE)
  )
  # Restored after.
  expect_identical(Sys.getenv("ELAN_HOME"), "before")
  expect_identical(Sys.getenv("LAKE_CACHE_DIR", unset = NA), NA_character_)
  expect_identical(getwd(), wd)
  # A lake from the PATH runs under the user's own ELAN_HOME.
  tc$elan_home <- NA_character_
  out <- lake_run(tc, project, "build")$output
  expect_identical(grep("^ELAN_HOME:", out, value = TRUE), "ELAN_HOME:before")
})

test_that("lean_module() is short, case-safe and the same for the same name", {
  expect_match(lean_module("loss_by_desk"), "^Q[0-9a-f]{12}$")
  expect_identical(lean_module("q"), lean_module("q"))
  expect_false(identical(lean_module("q"), lean_module("Q")))
  expect_match(lean_module("\u00e9t\u00e9 x"), "^Q[0-9a-f]{12}$")
})

test_that("the lakefile requires ZuProof from a local copy or the pinned revision", {
  withr::local_options(zuproof.lean_path = NULL)
  withr::local_envvar(ZUPROOF_LEAN_PATH = NA)
  git <- lean_lakefile()
  expect_match(git, sprintf("git = \"%s\"", zuproof_lean_git), fixed = TRUE)
  expect_match(git, sprintf("rev = \"%s\"", zuproof_lean_rev), fixed = TRUE)
  expect_match(git, "subDir = \"lean\"", fixed = TRUE)
  dir <- withr::local_tempdir(pattern = "a \"b\" c")
  withr::local_envvar(ZUPROOF_LEAN_PATH = dir)
  local <- lean_lakefile()
  expect_match(
    local,
    toml_string(normalizePath(dir, winslash = "/")),
    fixed = TRUE
  )
  expect_false(grepl("git =", local, fixed = TRUE))
  withr::local_options(zuproof.lean_path = file.path(dir, "x"))
  expect_match(lean_lakefile(), "/x\"", fixed = TRUE)
})

test_that("toml_string() escapes what TOML's basic strings need", {
  expect_identical(toml_string("C:/a b"), "\"C:/a b\"")
  expect_identical(toml_string("a\"b\\c"), "\"a\\\"b\\\\c\"")
  expect_identical(toml_string("tab\there"), "\"tab\\u0009here\"")
  expect_identical(toml_string("\u00e9"), "\"\u00e9\"")
})

test_that("check() runs in a cache directory with a space and letters beyond ASCII (Lean)", {
  utf8_session()
  local_check_env()
  q <- function(x) x[v > 0L, .(v)]
  claim(q, "v positive", all(v > 0L))
  r <- check(q, zutable::schema(v = int32), seed = 1L)
  expect_identical(unname(r$status), "proven")
  expect_identical(
    normalizePath(r$project),
    normalizePath(file.path(check_cache_root(), "R", "zuproof", "project"))
  )
  expect_match(r$project, " ", fixed = TRUE)
  expect_match(r$project, "\u00e9", fixed = TRUE)
  expect_true(file.exists(file.path(r$project, "lakefile.toml")))
  expect_identical(
    readLines(file.path(r$project, "lean-toolchain")),
    lean_toolchain_pin
  )
})
