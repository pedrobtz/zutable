# Helpers of test-install.R: install_elan() on local fixtures, no network.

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

# install_elan() checks its download with tools::sha256sum(), new in R
# 4.5.0, and refuses to install without it; zutable runs on R 4.2.
skip_without_sha256 <- function() {
  testthat::skip_if_not(
    exists("sha256sum", envir = asNamespace("tools"), inherits = FALSE),
    "tools::sha256sum() is new in R 4.5.0"
  )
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
  withr::with_dir(
    src,
    utils::tar(file.path(dir, file), "elan-init", compression = "gzip")
  )
  list(
    file = file,
    url = paste0(
      "file://",
      normalizePath(file.path(dir, file), winslash = "/")
    ),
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
  sort(list.files(
    root,
    recursive = TRUE,
    all.files = TRUE,
    include.dirs = TRUE
  ))
}
