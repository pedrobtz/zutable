# Where proof_check() finds Lean, and how it runs it (design §5.8, D14).

test_that("proof_check() without a toolchain stops with a classed error; lean_source() works", {
  withr::defer(claims_clear())
  local_no_toolchain()
  q <- function(x) x[v > 0L, .(n = count())]
  s <- zutable::schema(v = int32)
  proof_claim(q, "one row", all(n >= 0L))
  expect_null(lean_toolchain())
  expect_error(proof_check(q, s), class = "zutable_proof_toolchain_error")
  expect_snapshot(proof_check(q, s), error = TRUE)
  src <- lean_source(q, s)
  expect_s3_class(src, "zutable_proof_lean_source")
  expect_match(src, "def query", fixed = TRUE)
  # Nothing was written into the cache.
  expect_false(dir.exists(zt_proof_cache()))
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
    cache = fake_lake(file.path(home("cache"), "R", "zutable", "proof", "elan"))
  )
  # On the PATH, lake is looked up by name; Windows wants lake.exe there.
  path_found <- !is_windows()
  withr::local_options(zutable.elan_home = home("option"))
  withr::local_envvar(
    ZUTABLE_ELAN_HOME = home("zuproof env"),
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
    c(source = "zutable.elan_home", lake = normalizePath(lakes$option))
  )
  expect_identical(lean_toolchain()$elan_home, home("option"))
  withr::local_options(zutable.elan_home = NULL)
  expect_identical(
    found(),
    c(source = "ZUTABLE_ELAN_HOME", lake = normalizePath(lakes$zuproof_env))
  )
  withr::local_envvar(ZUTABLE_ELAN_HOME = NA)
  expect_identical(
    found(),
    c(source = "ELAN_HOME", lake = normalizePath(lakes$elan_env))
  )
  withr::local_envvar(ELAN_HOME = NA)
  if (path_found) {
    expect_identical(
      found(),
      c(source = "PATH", lake = normalizePath(lakes$path))
    )
    expect_identical(lean_toolchain()$elan_home, NA_character_)
  }
  withr::local_envvar(PATH = "")
  expect_identical(
    found(),
    c(source = "~/.elan", lake = normalizePath(lakes$user))
  )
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
  withr::local_options(zutable.elan_home = empty)
  withr::local_envvar(ZUTABLE_ELAN_HOME = "", ELAN_HOME = empty)
  expect_null(lean_toolchain())
  withr::local_options(zutable.elan_home = c("a", "b"))
  expect_null(lean_toolchain())
  withr::local_options(zutable.elan_home = NA_character_)
  expect_null(lean_toolchain())
})

test_that("the Lean release proof_check() asks for is the one lean/ pins", {
  pin <- readLines(root_file("lean", "lean-toolchain"))
  expect_identical(pin, lean_toolchain_pin)
})

test_that("local_envvars() sets and unsets until its caller returns", {
  withr::local_envvar(ZUTABLE_TEST_A = "old", ZUTABLE_TEST_B = NA)
  f <- function() {
    local_envvars(c(ZUTABLE_TEST_A = "new", ZUTABLE_TEST_B = "set"))
    Sys.getenv(c("ZUTABLE_TEST_A", "ZUTABLE_TEST_B"))
  }
  expect_identical(unname(f()), c("new", "set"))
  expect_identical(Sys.getenv("ZUTABLE_TEST_A"), "old")
  expect_identical(Sys.getenv("ZUTABLE_TEST_B", unset = NA), NA_character_)
  g <- function() {
    local_envvars(c(ZUTABLE_TEST_A = NA))
    stop("unwound")
  }
  expect_error(g(), "unwound")
  expect_identical(Sys.getenv("ZUTABLE_TEST_A"), "old")
})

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
    normalizePath(
      sub("^ELAN_HOME:", "", grep("^ELAN_HOME:", out, value = TRUE)),
      mustWork = FALSE
    ),
    normalizePath(elan, mustWork = FALSE)
  )
  expect_identical(
    normalizePath(
      sub("^LAKE_CACHE_DIR:", "", grep("^LAKE_CACHE_DIR:", out, value = TRUE)),
      mustWork = FALSE
    ),
    normalizePath(file.path(zt_proof_cache(), "lake"), mustWork = FALSE)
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
  withr::local_options(zutable.lean_path = NULL)
  withr::local_envvar(ZUTABLE_LEAN_PATH = NA)
  git <- lean_lakefile()
  # A commit, not a branch or a tag, which can move (design §5.8).
  expect_match(zt_proof_lean_rev, "^[0-9a-f]{40}$")
  expect_match(git, sprintf("git = \"%s\"", zt_proof_lean_git), fixed = TRUE)
  expect_match(git, sprintf("rev = \"%s\"", zt_proof_lean_rev), fixed = TRUE)
  expect_match(git, "subDir = \"lean\"", fixed = TRUE)
  # Windows allows no double quote in a file name.
  dir <- withr::local_tempdir(
    pattern = if (is_windows()) "a b c" else "a \"b\" c"
  )
  withr::local_envvar(ZUTABLE_LEAN_PATH = dir)
  local <- lean_lakefile()
  expect_match(
    local,
    toml_string(normalizePath(dir, winslash = "/")),
    fixed = TRUE
  )
  expect_false(grepl("git =", local, fixed = TRUE))
  withr::local_options(zutable.lean_path = file.path(dir, "x"))
  expect_match(lean_lakefile(), "/x\"", fixed = TRUE)
})

test_that("toml_string() escapes what TOML's basic strings need", {
  expect_identical(toml_string("C:/a b"), "\"C:/a b\"")
  expect_identical(toml_string("a\"b\\c"), "\"a\\\"b\\\\c\"")
  expect_identical(toml_string("tab\there"), "\"tab\\u0009here\"")
  expect_identical(toml_string("\u00e9"), "\"\u00e9\"")
})

# The pinned ZuProof (design \u00a75.8) ----------------------------------------------

test_that("the pinned commit's lean/ is the lean/ beside this R code", {
  lean <- root_file("lean")
  git <- Sys.which("git")
  if (!nzchar(git)) {
    testthat::skip("no git")
  }
  root <- normalizePath(dirname(lean), winslash = "/")
  run_git <- function(...) {
    suppressWarnings(system2(
      git,
      c("-C", shQuote(root), ...),
      stdout = TRUE,
      stderr = TRUE
    ))
  }
  inside <- run_git("rev-parse", "--is-inside-work-tree")
  if (!identical(inside, "true")) {
    testthat::skip("the package root is not a git work tree")
  }
  found <- run_git("cat-file", "-e", paste0(zt_proof_lean_rev, "^{commit}"))
  if (!is.null(attr(found, "status"))) {
    # A shallow clone (actions/checkout's default) may not have it; a full
    # one, lean.yaml's, must.
    if (identical(run_git("rev-parse", "--is-shallow-repository"), "true")) {
      testthat::skip("the pinned commit is not in this shallow clone")
    }
    testthat::fail(sprintf(
      "the pinned commit %s is not in the repository",
      zt_proof_lean_rev
    ))
    return(invisible())
  }
  diff <- run_git("diff", "--stat", zt_proof_lean_rev, "--", "lean")
  expect_identical(attr(diff, "status"), NULL)
  expect_identical(diff, character())
})

test_that("proof_check()'s lakefile resolves to the pinned commit (Lean, network)", {
  skip_if_no_lean()
  testthat::skip_on_cran()
  tc <- lean_toolchain()
  withr::local_options(zutable.lean_path = NULL)
  withr::local_envvar(
    ZUTABLE_LEAN_PATH = NA,
    R_USER_CACHE_DIR = withr::local_tempdir()
  )
  project <- check_project()
  expect_match(
    paste(readLines(file.path(project, "lakefile.toml")), collapse = "\n"),
    sprintf("rev = \"%s\"", zt_proof_lean_rev),
    fixed = TRUE
  )
  out <- lake_run(tc, project, c("update", "--keep-toolchain"))
  expect_identical(out$status, 0L, info = paste(out$output, collapse = "\n"))
  manifest <- readLines(
    file.path(project, "lake-manifest.json"),
    encoding = "UTF-8"
  )
  expect_true(any(grepl(
    sprintf("\"rev\": \"%s\"", zt_proof_lean_rev),
    manifest,
    fixed = TRUE
  )))
  expect_true(file.exists(
    file.path(project, ".lake", "packages", "zuproof", "lean", "ZuProof.lean")
  ))
})

test_that("proof_check() runs in a cache directory with a space and letters beyond ASCII (Lean)", {
  utf8_session()
  local_check_env()
  q <- function(x) x[v > 0L, .(v)]
  proof_claim(q, "v positive", all(v > 0L))
  r <- proof_check(q, zutable::schema(v = int32), seed = 1L)
  expect_identical(unname(r$status), "proven")
  expect_identical(
    normalizePath(r$project),
    normalizePath(file.path(check_cache_root(), "R", "zutable", "proof", "project"))
  )
  expect_match(r$project, " ", fixed = TRUE)
  expect_match(r$project, "\u00e9", fixed = TRUE)
  expect_true(file.exists(file.path(r$project, "lakefile.toml")))
  expect_identical(
    readLines(file.path(r$project, "lean-toolchain")),
    lean_toolchain_pin
  )
})

# Time limits (zuproof#22) -------------------------------------------------------------

test_that("lake_run() stops lake at the time limit, its children with it (#22)", {
  dir <- withr::local_tempdir()
  withr::local_envvar(R_USER_CACHE_DIR = file.path(dir, "cache"))
  tc <- list(
    lake = sleeping_lake(dir),
    elan_home = NA_character_,
    source = "test"
  )
  marker <- function(name) file.path(dir, name)
  printed <- function(res) {
    intersect(trimws(res$output), c("started", "finished"))
  }
  # The limit is 3 s; the runs straddle it at 1 s and 6 s, apart enough
  # for a slow runner (at the limit itself, which side wins is the OS's).
  res <- lake_run(tc, dir, c("1", marker("under"), "7"), timeout = 3)
  expect_identical(res$status, 7L)
  expect_false(res$timed_out)
  expect_identical(printed(res), c("started", "finished"))
  expect_true(file.exists(marker("under")))
  start <- proc.time()[["elapsed"]]
  res <- lake_run(tc, dir, c("6", marker("over"), "7"), timeout = 3)
  took <- proc.time()[["elapsed"]] - start
  expect_true(res$timed_out)
  expect_identical(res$status, 124L)
  expect_gte(took, 3)
  expect_lt(took, 6)
  # What it printed before the limit is kept.
  expect_identical(printed(res), "started")
  # Nothing is left running: the child would have written the marker by
  # 6 s.
  Sys.sleep(max(0, 9 - (proc.time()[["elapsed"]] - start)))
  expect_false(file.exists(marker("over")))
  # 124 within the limit is lake's own status, not the limit's.
  res <- lake_run(tc, dir, c("0", marker("own"), "124"), timeout = 3)
  expect_identical(res$status, 124L)
  expect_false(res$timed_out)
  # No limit: Inf, as proof_check() gives the dependencies' build, and 0.
  for (none in list(Inf, 0)) {
    res <- lake_run(tc, dir, c("1", marker("none"), "0"), timeout = none)
    expect_identical(res$status, 0L)
    expect_false(res$timed_out)
  }
})

test_that("run_command() waits for an output file it cannot open yet, then reads it", {
  # On Windows, after a stop at the limit, a process R's job terminated can
  # hold the output file a moment after system2() returns, and nobody can
  # open it meanwhile (R opens it with no sharing).
  dir <- withr::local_tempdir()
  tries <- 0L
  locked <- function(times) {
    function(path) {
      tries <<- tries + 1L
      if (tries <= times) {
        stop("cannot open the connection")
      }
      file(path, "r")
    }
  }
  rscript <- file.path(R.home("bin"), "Rscript")
  args <- c("-e", "cat('one\\ntwo\\n')")
  res <- run_command(rscript, args, dir, open = locked(3L))
  expect_identical(res$status, 0L)
  expect_identical(res$output, c("one", "two"))
  expect_identical(tries, 4L)
  # It gives up after `wait` seconds with a warning, not an error, and
  # what it could read, nothing.
  out <- withr::local_tempfile(lines = "kept")
  tries <- 0L
  expect_warning(
    lines <- output_read(out, open = locked(.Machine$integer.max), wait = 0.3),
    "could not be read"
  )
  expect_identical(lines, character())
  expect_gt(tries, 1L)
  # A file that is not there is no output, at once.
  tries <- 0L
  expect_identical(
    output_read(file.path(dir, "none"), open = locked(0L)),
    character()
  )
  expect_identical(tries, 0L)
  # The default reads the file as UTF-8.
  writeLines(enc2utf8("café"), out, useBytes = TRUE)
  expect_identical(output_read(out), "café")
})

test_that("proof_check() stops a proof at the limit, then tests the claim (#22)", {
  skip_on_os("windows") # scripted_lake() is a shell script
  withr::defer(claims_clear())
  # The stand-in comes first in the lookup (D14); the PATH stays, for its
  # shell's sleep.
  dir <- withr::local_tempdir()
  withr::local_envvar(R_USER_CACHE_DIR = file.path(dir, "cache"))
  withr::local_options(zutable.elan_home = dir)
  s <- zutable::schema(v = int32)
  q <- function(x) x[v > 0L, .(v)]
  proof_claim(q, "v positive", all(v > 0L))
  # The dependencies' build runs past the limit and is not stopped; the
  # proof is.
  scripted_lake(
    dir,
    list(
      "build ZuProof zuproof_kernel" = list(sleep = 3),
      "build *.Claims" = list(),
      "build *.Proof1" = list(sleep = 20, status = 1L),
      "lean */Test1.lean" = list(output = "#zuproof tested 1")
    )
  )
  r <- proof_check(q, s, seed = 1L, timeout = 2)
  expect_identical(r$timeout, 2)
  cl <- r$claims[[1L]]
  expect_identical(cl$status, "tested")
  expect_identical(cl$stopped, "proof")
  steps <- vapply(r$log, function(l) l$args[[2L]], "")
  expect_identical(
    sub("^Checks[./]Q[0-9a-f]+[./]", "", steps),
    c("ZuProof", "Claims", "Proof1", "Test1.lean")
  )
  expect_identical(
    vapply(r$log, `[[`, NA, "timed_out"),
    c(FALSE, FALSE, TRUE, FALSE)
  )
  out <- utils::capture.output(print(r))
  at <- grep("v positive", out, fixed = TRUE)
  expect_match(out[[at]], "tested: no counterexample in 100 random tables")
  expect_identical(out[[at + 1L]], "    no proof: stopped after 2 s")
  # A test stopped at the limit: unknown, and why.
  scripted_lake(
    dir,
    list(
      "build ZuProof zuproof_kernel" = list(),
      "build *.Claims" = list(),
      "build *.Proof1" = list(status = 1L),
      "lean */Test1.lean" = list(sleep = 20)
    )
  )
  r <- proof_check(q, s, seed = 1L, timeout = 2)
  cl <- r$claims[[1L]]
  expect_identical(cl$status, "unknown")
  expect_identical(cl$stopped, "test")
  out <- utils::capture.output(print(r))
  at <- grep("v positive", out, fixed = TRUE)
  expect_match(out[[at]], "unknown: testing stopped after 2 s$")
  expect_false(any(grepl("no proof", out, fixed = TRUE)))
})

test_that("proof_check() stops with a Lean error when the claims' build or the differential test runs out of time (#22)", {
  skip_on_os("windows") # scripted_lake() is a shell script
  withr::defer(claims_clear())
  # The stand-in comes first in the lookup (D14); the PATH stays, for its
  # shell's sleep.
  dir <- withr::local_tempdir()
  withr::local_envvar(R_USER_CACHE_DIR = file.path(dir, "cache"))
  withr::local_options(zutable.elan_home = dir)
  s <- zutable::schema(v = int32)
  q <- function(x) x[v > 0L, .(v)]
  proof_claim(q, "v positive", all(v > 0L))
  scripted_lake(
    dir,
    list(
      "build ZuProof zuproof_kernel" = list(),
      "build *.Claims" = list(sleep = 20)
    )
  )
  cnd <- expect_error(
    proof_check(q, s, seed = 1L, timeout = 2),
    class = "zutable_proof_lean_error"
  )
  expect_identical(cnd$timeout, 2)
  expect_identical(cnd$status, 124L)
  expect_match(conditionMessage(cnd), "stopped after 2 s", fixed = TRUE)
  # A translation's differential test, before any proof.
  inc <- function(v) v + 1L
  t <- function(x) x[, .(w = r(inc(v), int32))]
  proof_claim(t, "w positive", all(w > 0L))
  scripted_lake(
    dir,
    list(
      "build ZuProof zuproof_kernel" = list(),
      "lean */Diff.lean" = list(sleep = 20)
    )
  )
  cnd <- expect_error(
    proof_check(t, s, seed = 1L, timeout = 2),
    class = "zutable_proof_lean_error"
  )
  expect_identical(cnd$timeout, 2)
  # The dependencies failing to build is a Lean error too, and nothing
  # after it runs.
  scripted_lake(dir, list("build ZuProof zuproof_kernel" = list(status = 1L)))
  cnd <- expect_error(proof_check(q, s, seed = 1L), class = "zutable_proof_lean_error")
  expect_identical(cnd$status, 1L)
})

test_that("proof_check() stops a Lean proof at the limit, and Lean runs again after it (Lean, #22)", {
  local_check_env()
  s <- zutable::schema(g = string, v = int32, z = float64)
  # On the exact reading of this pair the script's grind runs for minutes
  # (Lean v4.36.0): the rows part, n = ((v + 2147483647) - 2147483647) + 1
  # against v + 1. On Float it fails at once.
  doubled <- function(x) x[, .(g, w = z * 2, n = v + 1L)]
  shifted <- function(x) {
    x[, .(g, w = z + z, n = ((v + 2147483647L) - 2147483647L) + 1L)]
  }
  proof_same(doubled, shifted)
  start <- proc.time()[["elapsed"]]
  r <- proof_check(doubled, s, seed = 20261211L, timeout = 5)
  took <- proc.time()[["elapsed"]] - start
  steps <- vapply(r$log, function(l) l$args[[2L]], "")
  expect_identical(
    sub("^Checks[./]Q[0-9a-f]+[./]", "", steps),
    c("ZuProof", "Claims", "Proof1", "Exact1", "Test1.lean")
  )
  exact <- r$log[[4L]]
  expect_true(exact$timed_out)
  expect_identical(exact$status, 124L)
  expect_false(any(vapply(r$log[-4L], `[[`, NA, "timed_out")))
  # Not proven, the reason kept; then the test ran, in a project the stop
  # left as Lean can build it, and found the claim false: the same rows on
  # the exact reading, but q2 raises where q1 does not (D25).
  cl <- r$claims[[1L]]
  expect_identical(cl$stopped, "proof")
  expect_identical(cl$status, "false")
  expect_identical(cl$replay$raised, "shifted")
  expect_identical(r$log[[5L]]$status, 0L)
  expect_lt(took, 90)
  out <- utils::capture.output(print(r))
  expect_true("    no proof: stopped after 5 s" %in% out)
})
