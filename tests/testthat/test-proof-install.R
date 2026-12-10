# install_elan() and uninstall_elan() (design D14), against a local fixture:
# no network. The real download, from GitHub with the pinned checksum, runs
# on the platform legs (tools/ci/platform.sh).

# A directory standing in for the user's: HOME and the cache redirected
# under one temporary root, so a test sees every file the installer writes.
local_install_root <- function(env = parent.frame()) {
  root <- withr::local_tempdir(pattern = "install root", .local_envir = env)
  dir.create(file.path(root, "home"))
  withr::local_envvar(
    HOME = file.path(root, "home"),
    USERPROFILE = file.path(root, "home"),
    R_USER_CACHE_DIR = file.path(root, "cache"),
    .local_envir = env
  )
  root
}

# An archive like elan's, holding an elan-init that writes ELAN_HOME/bin/lake
# and records its arguments; its file name and SHA-256.
elan_fixture <- function(dir, status = 0L) {
  src <- file.path(dir, "src")
  dir.create(src)
  init <- file.path(src, "elan-init")
  writeLines(
    c(
      "#!/bin/sh",
      "mkdir -p \"$ELAN_HOME/bin\"",
      "printf '%s\\n' \"$@\" > \"$ELAN_HOME/args\"",
      "touch \"$ELAN_HOME/bin/lake\"",
      sprintf("exit %d", status)
    ),
    init
  )
  Sys.chmod(init, "0755")
  file <- "elan-test.tar.gz"
  withr::with_dir(src, utils::tar(file.path(dir, file), "elan-init", compression = "gzip"))
  list(
    file = file,
    url = paste0("file://", normalizePath(file.path(dir, file), winslash = "/")),
    sha256 = sha256_file(file.path(dir, file))
  )
}

# A runner standing in for elan-init's process, on every OS: it records
# what it was given and installs a lake.
recording_init <- function(log) {
  function(command, args, elan_home, dir) {
    log$calls[[length(log$calls) + 1L]] <- list(
      command = basename(command),
      args = args,
      elan_home = elan_home,
      elan_home_env = Sys.getenv("ELAN_HOME")
    )
    fake_lake(elan_home)
    list(status = 0L, output = "installed")
  }
}

# Every file under `root`, relative to it.
files_under <- function(root) {
  sort(list.files(root, recursive = TRUE, all.files = TRUE, include.dirs = TRUE))
}

test_that("elan_asset() picks the pinned archive for each platform", {
  a <- elan_release$assets
  cases <- list(
    c("Darwin", "x86_64", "elan-x86_64-apple-darwin.tar.gz"),
    c("Darwin", "arm64", "elan-aarch64-apple-darwin.tar.gz"),
    c("Linux", "x86_64", "elan-x86_64-unknown-linux-gnu.tar.gz"),
    c("Linux", "aarch64", "elan-aarch64-unknown-linux-gnu.tar.gz"),
    c("Windows", "x86-64", "elan-x86_64-pc-windows-msvc.zip"),
    c("Windows", "AMD64", "elan-x86_64-pc-windows-msvc.zip")
  )
  for (cs in cases) {
    got <- elan_asset(cs[[1L]], cs[[2L]])
    expect_identical(got$file, cs[[3L]])
    expect_identical(got$sha256, a$sha256[a$file == cs[[3L]]])
    expect_match(got$sha256, "^[0-9a-f]{64}$")
  }
  for (cs in list(c("SunOS", "x86_64"), c("Linux", "i686"), c("Windows", "arm64"))) {
    expect_error(elan_asset(cs[[1L]], cs[[2L]]), class = "zuproof_install_error")
  }
  expect_identical(elan_release$url, sprintf(
    "https://github.com/leanprover/elan/releases/download/%s/",
    elan_release$version
  ))
})

test_that("install_elan() asks for the pinned URL and checksum of this platform", {
  local_install_root()
  seen <- NULL
  local_mocked_bindings(elan_install = function(dir, url, file, sha256, ...) {
    seen <<- list(dir = dir, url = url, file = file, sha256 = sha256)
    invisible(dir)
  })
  install_elan()
  asset <- elan_asset()
  expect_identical(seen$url, paste0(elan_release$url, asset$file))
  expect_identical(seen$sha256, asset$sha256)
  expect_identical(seen$dir, elan_dir())
})

test_that("install_elan() refuses a force that is not TRUE or FALSE", {
  local_install_root()
  for (f in list(NA, "yes", c(TRUE, FALSE), logical(), 1, NULL)) {
    expect_error(install_elan(force = f), class = "zuproof_type_error")
  }
})

test_that("elan_install() installs under the cache only, and uninstall_elan() leaves nothing", {
  skip_on_os("windows")
  root <- local_install_root()
  fx <- elan_fixture(withr::local_tempdir())
  before <- files_under(root)
  elan_install(elan_dir(), fx$url, fx$file, fx$sha256)
  # elan-init ran with what D14 says, in ELAN_HOME under the cache.
  expect_identical(
    readLines(file.path(elan_dir(), "args")),
    c("-y", "--no-modify-path", "--default-toolchain", lean_toolchain_pin)
  )
  new <- setdiff(files_under(root), before)
  expect_true(all(startsWith(new, "cache")))
  expect_identical(files_under(file.path(root, "home")), character())
  expect_false(dir.exists(file.path(zuproof_cache(), "elan-download")))
  # check() finds it.
  withr::local_options(zuproof.elan_home = NULL)
  withr::local_envvar(ZUPROOF_ELAN_HOME = NA, ELAN_HOME = NA, PATH = "")
  expect_identical(lean_toolchain()$source, "install_elan()")
  # Installed already: a message, and nothing downloaded.
  local_mocked_bindings(elan_install = function(...) stop("downloaded"))
  expect_message(install_elan(), "already installed")
  expect_true(uninstall_elan())
  # Nothing is left but the empty directories above zuproof's, which are
  # R's per-user cache (tools::R_user_dir()), shared by every package.
  expect_false(dir.exists(zuproof_cache()))
  left <- setdiff(files_under(root), before)
  expect_true(all(left %in% c("cache", "cache/R")))
  expect_identical(list.files(file.path(root, "cache"), recursive = TRUE), character())
  expect_false(uninstall_elan())
})

test_that("elan_install() runs elan-init with ELAN_HOME set, on every OS", {
  root <- local_install_root()
  withr::local_envvar(ELAN_HOME = "user's")
  dir <- withr::local_tempdir()
  src <- file.path(dir, "src")
  dir.create(src)
  init <- if (is_windows()) "elan-init.exe" else "elan-init"
  writeLines("not run", file.path(src, init))
  file <- if (is_windows()) "elan-test.zip" else "elan-test.tar.gz"
  withr::with_dir(src, {
    if (is_windows()) utils::zip(file.path(dir, file), init, flags = "-q")
    else utils::tar(file.path(dir, file), init, compression = "gzip")
  })
  url <- paste0("file://", normalizePath(file.path(dir, file), winslash = "/"))
  if (is_windows()) url <- sub("^file://", "file:///", url)
  log <- new.env()
  log$calls <- list()
  elan_install(
    elan_dir(),
    url,
    file,
    sha256_file(file.path(dir, file)),
    run = recording_init(log)
  )
  expect_length(log$calls, 1L)
  call <- log$calls[[1L]]
  expect_identical(call$command, init)
  expect_identical(
    call$args,
    c("-y", "--no-modify-path", "--default-toolchain", lean_toolchain_pin)
  )
  expect_identical(call$elan_home, elan_dir())
  expect_false(is.null(elan_lake(elan_dir())))
  expect_identical(Sys.getenv("ELAN_HOME"), "user's")
  expect_true(uninstall_elan())
  expect_false(dir.exists(zuproof_cache()))
})

test_that("run_elan_init() gives elan-init ELAN_HOME and restores it", {
  skip_on_os("windows")
  withr::local_envvar(ELAN_HOME = "before")
  dir <- withr::local_tempdir()
  script <- file.path(dir, "show")
  writeLines(c("#!/bin/sh", "echo \"$ELAN_HOME\"", "echo \"$1\""), script)
  Sys.chmod(script, "0755")
  res <- run_elan_init(script, "a b", elan_home = file.path(dir, "elan x"), dir = dir)
  expect_identical(res$output, c(file.path(dir, "elan x"), "a b"))
  expect_identical(Sys.getenv("ELAN_HOME"), "before")
})

test_that("a download whose checksum differs is refused, and nothing is installed", {
  skip_on_os("windows")
  root <- local_install_root()
  fx <- elan_fixture(withr::local_tempdir())
  before <- files_under(root)
  wrong <- paste(rev(strsplit(fx$sha256, "")[[1L]]), collapse = "")
  log <- new.env()
  log$calls <- list()
  err <- expect_error(
    elan_install(elan_dir(), fx$url, fx$file, wrong, run = recording_init(log)),
    class = "zuproof_install_error"
  )
  expect_identical(err$reason, "checksum")
  expect_length(log$calls, 0L)
  expect_false(dir.exists(elan_dir()))
  expect_identical(setdiff(files_under(root), c(before, "cache", "cache/R", "cache/R/zuproof")), character())
  expect_false(dir.exists(file.path(zuproof_cache(), "elan-download")))
})

test_that("a failed download and a failing elan-init install nothing", {
  skip_on_os("windows")
  local_install_root()
  dir <- withr::local_tempdir()
  err <- expect_error(
    elan_install(
      elan_dir(),
      paste0("file://", file.path(dir, "absent.tar.gz")),
      "absent.tar.gz",
      strrep("0", 64L)
    ),
    class = "zuproof_install_error"
  )
  expect_identical(err$reason, "download")
  fx <- elan_fixture(dir, status = 1L)
  err <- expect_error(
    elan_install(elan_dir(), fx$url, fx$file, fx$sha256),
    class = "zuproof_install_error"
  )
  expect_identical(err$reason, "elan-init")
  expect_false(dir.exists(elan_dir()))
  expect_false(dir.exists(file.path(zuproof_cache(), "elan-download")))
})

test_that("an archive without elan-init is refused", {
  skip_on_os("windows")
  local_install_root()
  dir <- withr::local_tempdir()
  src <- file.path(dir, "src")
  dir.create(src)
  writeLines("x", file.path(src, "README"))
  withr::with_dir(src, utils::tar(file.path(dir, "e.tar.gz"), "README", compression = "gzip"))
  err <- expect_error(
    elan_install(
      elan_dir(),
      paste0("file://", file.path(dir, "e.tar.gz")),
      "e.tar.gz",
      sha256_file(file.path(dir, "e.tar.gz"))
    ),
    class = "zuproof_install_error"
  )
  expect_identical(err$reason, "archive")
})
