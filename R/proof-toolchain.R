# The Lean toolchain (design §5.8, D14): where proof_check() finds `lake`, how it
# runs it, and the elan that install_elan() manages.

# The Lean release the Lake projects proof_check() writes ask for: the one
# lean/lean-toolchain pins (test-toolchain.R compares them).
lean_toolchain_pin <- "leanprover/lean4:v4.36.0"

# The elan release install_elan() downloads, with the SHA-256 of each
# platform's archive as GitHub publishes it. v4.4.0 (2026-11-18): the
# newest release at least two weeks old when it was pinned (2026-12-10).
elan_release <- list(
  version = "v4.4.0",
  url = "https://github.com/leanprover/elan/releases/download/v4.4.0/",
  assets = data.frame(
    os = c("darwin", "darwin", "linux", "linux", "windows"),
    arch = c("x86_64", "aarch64", "x86_64", "aarch64", "x86_64"),
    file = c(
      "elan-x86_64-apple-darwin.tar.gz",
      "elan-aarch64-apple-darwin.tar.gz",
      "elan-x86_64-unknown-linux-gnu.tar.gz",
      "elan-aarch64-unknown-linux-gnu.tar.gz",
      "elan-x86_64-pc-windows-msvc.zip"
    ),
    sha256 = c(
      "a5123096d662216ceaf69d68d6bbabb118c024d20d270bf0d639a830dd4ff97e",
      "27af24edeace839730e8c9119783f12d5f694327d4771605021ca09db1ab0a87",
      "0e8250aa2be86c7af929ade68db617af9edc8b9ccf6eaf5ece228250d0d032e2",
      "45cde3006f82f98804c94cf2ca4949d117060a5f3cc8afa62f523759947ee21f",
      "63f50605424284927799702347e2bdbd99d017b9d80ae083c65ee2189c4caf75"
    ),
    stringsAsFactors = FALSE
  )
)

is_windows <- function() identical(.Platform$OS.type, "windows")

# zuproof's cache: the elan install_elan() manages, Lake's cache and the
# Lake project proof_check() writes.
zt_proof_cache <- function() {
  file.path(tools::R_user_dir("zutable", "cache"), "proof")
}

elan_dir <- function() file.path(zt_proof_cache(), "elan")

# `lake` in the bin directory of an elan home, or NULL.
elan_lake <- function(home) {
  if (!is.character(home) || length(home) != 1L || is.na(home)) {
    return(NULL)
  }
  if (!nzchar(home)) {
    return(NULL)
  }
  lake <- file.path(home, "bin", if (is_windows()) "lake.exe" else "lake")
  if (file.exists(lake) && !dir.exists(lake)) lake
}

# The user's home as elan sees it: %USERPROFILE% on Windows, where R's `~`
# is the Documents folder, $HOME elsewhere.
user_home <- function() {
  Sys.getenv(if (is_windows()) "USERPROFILE" else "HOME")
}

# The toolchain proof_check() uses, in the order of design D14, or NULL: a list of
# `lake` (its path), `elan_home` (the elan home `lake` runs under, NA for a
# `lake` found on the PATH, which runs as the user's shell would run it) and
# `source`, which of the five places it came from.
lean_toolchain <- function() {
  opt <- getOption("zutable.elan_home")
  homes <- list(
    zutable.elan_home = if (is.character(opt)) opt,
    ZUTABLE_ELAN_HOME = Sys.getenv("ZUTABLE_ELAN_HOME"),
    ELAN_HOME = Sys.getenv("ELAN_HOME")
  )
  for (source in names(homes)) {
    lake <- elan_lake(homes[[source]])
    if (!is.null(lake)) {
      return(list(lake = lake, elan_home = homes[[source]], source = source))
    }
  }
  path <- unname(Sys.which("lake"))
  if (nzchar(path)) {
    return(list(lake = path, elan_home = NA_character_, source = "PATH"))
  }
  home <- user_home()
  if (nzchar(home)) {
    lake <- elan_lake(file.path(home, ".elan"))
    if (!is.null(lake)) {
      return(list(
        lake = lake,
        elan_home = file.path(home, ".elan"),
        source = "~/.elan"
      ))
    }
  }
  lake <- elan_lake(elan_dir())
  if (!is.null(lake)) {
    return(list(lake = lake, elan_home = elan_dir(), source = "install_elan()"))
  }
  NULL
}

lean_toolchain_or_stop <- function(call = NULL) {
  tc <- lean_toolchain()
  if (is.null(tc)) {
    zt_proof_abort(
      "toolchain",
      paste(
        "proof_check() needs a Lean toolchain, and found none: no `lake` in the",
        "option zutable.elan_home, $ZUTABLE_ELAN_HOME, $ELAN_HOME, on the",
        "PATH, in ~/.elan, or from install_elan(). Install elan from",
        "https://lean-lang.org, or run zutable::install_elan(), which",
        "installs it under `proof` in tools::R_user_dir(\"zutable\", \"cache\").",
        "lean_source() needs no toolchain."
      ),
      .call = call
    )
  }
  tc
}

# Sets environment variables (a named character vector; NA unsets) until
# the calling function returns: Sys.setenv(), because system2(env = ) does
# not work on Windows (design D14).
local_envvars <- function(vars, frame = parent.frame()) {
  old <- Sys.getenv(names(vars), unset = NA, names = TRUE)
  restore <- function() {
    set <- old[!is.na(old)]
    if (length(set)) {
      do.call(Sys.setenv, as.list(set))
    }
    unset <- names(old)[is.na(old)]
    if (length(unset)) Sys.unsetenv(unset)
  }
  do.call(
    base::on.exit,
    list(as.call(list(restore)), TRUE, FALSE),
    envir = frame
  )
  set <- vars[!is.na(vars)]
  if (length(set)) {
    do.call(Sys.setenv, as.list(set))
  }
  unset <- names(vars)[is.na(vars)]
  if (length(unset)) {
    Sys.unsetenv(unset)
  }
  invisible(old)
}

# Runs `command` with `args` (each passed as one argument, or as written
# when `quote` is FALSE) in `dir`, for at most `timeout` seconds (0 or Inf:
# no limit): a list of `status`, `output`, its stdout and stderr lines as
# UTF-8, and `timed_out`, whether it was stopped at the limit.
#
# The limit is system2()'s (zuproof#22): R stops the command and the processes it
# started (on Unix SIGINT to its process group, then SIGTERM and SIGKILL;
# on Windows its job object), keeps what it printed, and gives status 124.
# A command can exit with 124 itself, so the status counts as the limit's
# only when the limit had passed. The output goes to a file, not to R
# through a pipe: on Windows, R stops a piped command at the limit but not
# its job, so the lean processes lake started ran on until R exited
# (src/gnuwin32/run.c, threadedwait(), R 4.6.2). `open` is how the file is
# opened (output_read()).
run_command <- function(
  command,
  args,
  dir,
  quote = TRUE,
  timeout = 0,
  open = output_open
) {
  old <- setwd(dir)
  on.exit(setwd(old), add = TRUE)
  out <- tempfile("zutable-proof-run-", fileext = ".txt")
  on.exit(unlink(out), add = TRUE)
  limit <- if (is.finite(timeout)) timeout else 0
  start <- proc.time()[["elapsed"]]
  status <- suppressWarnings(system2(
    command,
    if (quote) shQuote(args) else args,
    stdout = out,
    stderr = out,
    timeout = limit
  ))
  took <- proc.time()[["elapsed"]] - start
  status <- as.integer(status)
  output <- output_read(out, open = open)
  list(
    status = status,
    output = output,
    timed_out = limit > 0 && identical(status, 124L) && took + 0.5 >= limit
  )
}

# Reads the file `path` a command's output went to, as UTF-8 lines, none
# when there is no file. When the file cannot be opened it tries again
# for up to `wait` seconds, then warns and gives no lines: an output it
# cannot read is no reason for proof_check() to stop.
#
# On Windows the file can stay locked a moment after system2() returns
# from a stop at the limit. R opens it for the command with no sharing
# (getOutputHandle()), and the processes the command started inherit the
# handle: elan's `lake` proxy starts the toolchain's lake.exe. At the limit
# R terminates the command, then its job object, and waits for the job to
# count no processes, for at most the limit again (pwait2(), waitForJob():
# src/gnuwin32/run.c, R 4.6.2). Termination is asynchronous: a process can
# leave the count, or outlast that wait, before Windows has closed its
# handles, and opening the file fails with "Permission denied" meanwhile.
# Once the file opens, no process holds it any more.
output_read <- function(path, open = output_open, wait = 10) {
  if (!file.exists(path)) {
    return(character())
  }
  deadline <- proc.time()[["elapsed"]] + wait
  repeat {
    con <- tryCatch(suppressWarnings(open(path)), error = function(e) NULL)
    if (!is.null(con)) {
      break
    }
    if (proc.time()[["elapsed"]] >= deadline) {
      warning(
        "the output of a Lean run could not be read: ",
        "its file stayed locked for ",
        wait,
        " s",
        call. = FALSE
      )
      return(character())
    }
    Sys.sleep(0.1)
  }
  on.exit(close(con))
  readLines(con, warn = FALSE, encoding = "UTF-8")
}

# How output_read() opens a file, as readLines() opens a file name.
output_open <- function(path) file(path, "r")

# Runs `lake` of the toolchain `tc` with `args` in the Lake project `dir`,
# with LAKE_CACHE_DIR set to zuproof's cache and ELAN_HOME to the
# toolchain's elan home (left as it is for a `lake` found on the PATH), both
# restored on exit, for at most `timeout` seconds (run_command()). `lake`
# runs in `dir`: elan picks the Lean release from the lean-toolchain file of
# the working directory.
lake_run <- function(tc, dir, args, timeout = 0) {
  vars <- c(LAKE_CACHE_DIR = file.path(zt_proof_cache(), "lake"))
  if (!is.na(tc$elan_home)) {
    vars[["ELAN_HOME"]] <- tc$elan_home
  }
  local_envvars(vars)
  run_command(tc$lake, args, dir, timeout = timeout)
}

#' Install and remove the Lean toolchain zuproof manages
#'
#' [proof_check()] needs `lake`, Lean's build tool, which elan, Lean's toolchain
#' manager, installs. `install_elan()` installs elan and the Lean release
#' the Lean model needs into zuproof's cache directory,
#' `proof` under `tools::R_user_dir("zutable", "cache")`, and nowhere else: it does not
#' touch your shell profile or `PATH`. `uninstall_elan()` removes it again.
#'
#' Nothing in zuproof installs a toolchain unless you call
#' `install_elan()`. Without one, [lean_source()] still works.
#'
#' @section Where proof_check() finds Lean:
#' [proof_check()] uses the first `lake` it finds, in this order:
#'
#' 1. the `bin` directory of the option `zutable.elan_home`, or of the
#'    environment variable `ZUTABLE_ELAN_HOME`;
#' 2. the `bin` directory of `ELAN_HOME`, elan's own setting;
#' 3. `lake` on the `PATH`;
#' 4. `~/.elan/bin`, where elan installs by default and which a GUI session
#'    often does not have on its `PATH`;
#' 5. the elan `install_elan()` installed.
#'
#' @section What is downloaded:
#' elan `r elan_release$version`, the archive for your platform from
#' elan's GitHub releases, checked against the SHA-256 zuproof records for
#' it before anything runs, then its installer, `elan-init`, with
#' `--no-modify-path`. The installer downloads the Lean release zuproof
#' needs (`r lean_toolchain_pin`), a few hundred megabytes. Platforms:
#' macOS and Linux on x86_64 and ARM64, and Windows on x86_64.
#'
#' @param force Whether to install again over an elan `install_elan()`
#'   installed before.
#' @return `install_elan()`: the elan directory, invisibly.
#'   `uninstall_elan()`: whether there was one to remove, invisibly.
#' @export
#' @examples
#' # Not run: it downloads and installs elan and Lean.
#' \dontrun{
#' install_elan()
#' uninstall_elan()
#' }
install_elan <- function(force = FALSE) {
  call <- sys.call()
  if (!is.logical(force) || length(force) != 1L || is.na(force)) {
    zt_proof_abort("type", "`force` is TRUE or FALSE", .call = call)
  }
  dir <- elan_dir()
  if (!force && !is.null(elan_lake(dir))) {
    message("elan is already installed in ", dir)
    return(invisible(dir))
  }
  asset <- elan_asset(call = call)
  elan_install(
    dir,
    url = paste0(elan_release$url, asset$file),
    file = asset$file,
    sha256 = asset$sha256,
    call = call
  )
}

#' @rdname install_elan
#' @export
uninstall_elan <- function() {
  dir <- elan_dir()
  found <- dir.exists(dir)
  unlink(dir, recursive = TRUE, force = TRUE)
  cache <- zt_proof_cache()
  if (
    dir.exists(cache) &&
      !length(list.files(cache, all.files = TRUE, no.. = TRUE))
  ) {
    unlink(cache, recursive = TRUE, force = TRUE)
  }
  invisible(found)
}

# The archive of elan_release for a platform, or a refusal.
elan_asset <- function(
  sysname = Sys.info()[["sysname"]],
  machine = Sys.info()[["machine"]],
  call = NULL
) {
  os <- switch(
    tolower(sysname),
    darwin = "darwin",
    linux = "linux",
    windows = "windows",
    NA_character_
  )
  arch <- switch(
    tolower(machine),
    x86_64 = ,
    `x86-64` = ,
    amd64 = "x86_64",
    arm64 = ,
    aarch64 = "aarch64",
    NA_character_
  )
  a <- elan_release$assets
  row <- which(a$os == os & a$arch == arch)
  if (length(row) != 1L) {
    zt_proof_abort(
      "install",
      sprintf(
        paste(
          "elan %s has no release for %s on %s; install elan from",
          "https://lean-lang.org and proof_check() finds it"
        ),
        elan_release$version,
        sysname,
        machine
      ),
      reason = "platform",
      .call = call
    )
  }
  as.list(a[row, ])
}

# The SHA-256 of a file, in lowercase hexadecimal: tools::sha256sum(), new
# in R 4.5.0.
sha256_file <- function(path, call = NULL) {
  f <- get0("sha256sum", envir = asNamespace("tools"), inherits = FALSE)
  if (!is.function(f)) {
    zt_proof_abort(
      "install",
      "install_elan() checks the download with tools::sha256sum(), new in R 4.5.0",
      reason = "sha256",
      .call = call
    )
  }
  unname(f(path))
}

# Downloads `url` into a staging directory under zuproof's cache, checks
# its SHA-256, unpacks it and runs its elan-init into `dir` (`run` runs a
# command: run_elan_init()). Everything it writes is under zuproof's cache;
# the staging directory is gone when it returns, and so is `dir` when the
# installer fails.
elan_install <- function(
  dir,
  url,
  file,
  sha256,
  run = run_elan_init,
  call = NULL
) {
  cache <- dirname(dir)
  stage <- file.path(cache, "elan-download")
  unlink(stage, recursive = TRUE, force = TRUE)
  dir.create(stage, recursive = TRUE, showWarnings = FALSE)
  on.exit(unlink(stage, recursive = TRUE, force = TRUE), add = TRUE)
  dest <- file.path(stage, file)
  status <- tryCatch(
    suppressWarnings(utils::download.file(
      url,
      dest,
      mode = "wb",
      quiet = TRUE
    )),
    error = function(e) conditionMessage(e)
  )
  if (!identical(status, 0L) || !file.exists(dest)) {
    zt_proof_abort(
      "install",
      sprintf(
        "could not download %s: %s",
        url,
        if (is.character(status)) status else "download.file() failed"
      ),
      reason = "download",
      .call = call
    )
  }
  got <- sha256_file(dest, call)
  if (!identical(got, sha256)) {
    zt_proof_abort(
      "install",
      sprintf(
        paste(
          "the download of %s is not the file zutable expects: its SHA-256",
          "is %s, not %s; nothing was installed"
        ),
        url,
        got,
        sha256
      ),
      reason = "checksum",
      .call = call
    )
  }
  files <- if (endsWith(file, ".zip")) {
    utils::unzip(dest, exdir = stage)
  } else {
    utils::untar(dest, exdir = stage)
    list.files(stage, recursive = TRUE, full.names = TRUE)
  }
  init <- file.path(stage, if (is_windows()) "elan-init.exe" else "elan-init")
  if (!file.exists(init)) {
    zt_proof_abort(
      "install",
      sprintf("%s holds no elan-init", file),
      reason = "archive",
      .call = call
    )
  }
  Sys.chmod(init, "755")
  res <- run(
    init,
    c("-y", "--no-modify-path", "--default-toolchain", lean_toolchain_pin),
    elan_home = dir,
    dir = stage
  )
  if (!identical(res$status, 0L) || is.null(elan_lake(dir))) {
    unlink(dir, recursive = TRUE, force = TRUE)
    zt_proof_abort(
      "install",
      paste(
        c(
          sprintf(
            "elan-init failed (status %s); nothing was installed:",
            format(res$status)
          ),
          # The last lines, each once: elan repeats its warnings, and a
          # condition message is cut at warning.length.
          rev(utils::head(unique(rev(res$output)), 10L))
        ),
        collapse = "\n"
      ),
      reason = "elan-init",
      output = res$output,
      status = res$status,
      .call = call
    )
  }
  invisible(dir)
}

# Runs elan-init with ELAN_HOME set to `elan_home`, restored on exit.
#
# elan picks its mode from the file name it was started by: as `elan-init`
# it installs, under any other name it runs as a proxy for a Lean tool. R
# on Windows starts a program by its 8.3 short name (ELAN-I~1.EXE: see
# expandcmd() in R's src/gnuwin32/run.c), so there elan-init is started
# through cmd.exe, which starts it by the name it is given.
run_elan_init <- function(command, args, elan_home, dir) {
  local_envvars(c(ELAN_HOME = elan_home))
  if (is_windows()) {
    return(run_command(
      "cmd",
      c("/d", "/s", "/c", cmd_line(command, args)),
      dir,
      quote = FALSE
    ))
  }
  run_command(command, args, dir)
}

# One command line for `cmd /s /c`: the program and each argument in double
# quotes, and the whole in one more pair, which /s strips.
cmd_line <- function(command, args) {
  if (
    anyNA(c(command, args)) || any(grepl("\"", c(command, args), fixed = TRUE))
  ) {
    stop("a command line for cmd.exe cannot hold NA or a double quote")
  }
  command <- gsub("/", "\\", command, fixed = TRUE)
  paste0("\"", paste0("\"", c(command, args), "\"", collapse = " "), "\"")
}
