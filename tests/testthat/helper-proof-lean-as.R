# A directory of the user's Lean modules, as proof_check(lean = ) takes it
# (design D17), for test-lean-as.R: the definitions its lean_as() calls name,
# in a module `Fixture`, under a path with a space and, in a UTF-8 session,
# a letter beyond ASCII. Removed when the calling test ends.
local_user_lean <- function(env = parent.frame()) {
  pattern <- if (isTRUE(l10n_info()[["UTF-8"]])) {
    "user lean é "
  } else {
    "user lean "
  }
  dir <- withr::local_tempdir(pattern = pattern, .local_envir = env)
  lines <- c(
    "import ZuProof",
    "",
    "/-! Definitions the tests' lean_as() calls name (test-lean-as.R). -/",
    "",
    "namespace Fixture",
    "",
    "/-- The value itself, on any type. -/",
    "def same {α : Type} (x : Option α) : Option α := x",
    "",
    "/-- The value itself, but -0 read as 0: `same` altered on one input. -/",
    "def sameButZero {φ : Type} [BEq φ] [OfNat φ 0] (x : Option φ) : Option φ :=",
    "  x.map fun v => if v == 0 then 0 else v",
    "",
    "/-- R's `abs()`, generic over the reading of float64. -/",
    "def absolute {φ : Type} [ZuProof.F64 φ] (x : Option φ) : Option φ :=",
    "  x.map ZuProof.F64.abs",
    "",
    "/-- The first of two values. -/",
    "def firstOf {α β : Type} (x : Option α) (_y : Option β) : Option α := x",
    "",
    "end Fixture"
  )
  write_utf8(
    paste0(paste(lines, collapse = "\n"), "\n"),
    file.path(dir, "Fixture.lean")
  )
  dir
}

# Every file and directory under `dir`, hidden ones included, with each
# file's size and MD5: equal fingerprints, equal bytes.
dir_fingerprint <- function(dir) {
  paths <- sort(list.files(
    dir,
    recursive = TRUE,
    all.files = TRUE,
    include.dirs = TRUE,
    no.. = TRUE
  ))
  full <- file.path(dir, paths)
  is_dir <- dir.exists(full)
  size <- rep(NA_real_, length(full))
  md5 <- rep(NA_character_, length(full))
  size[!is_dir] <- file.size(full[!is_dir])
  md5[!is_dir] <- unname(tools::md5sum(full[!is_dir]))
  data.frame(
    path = paths,
    dir = is_dir,
    size = size,
    md5 = md5,
    stringsAsFactors = FALSE
  )
}

# The inputs the differential test gives a function of the argument types
# `types` (design D21), as R reads them from Lean: the differential of a
# lean_as() translation of Fixture.firstOf (Fixture.same for one
# argument), run in proof_check()'s project with the user directory `dir`.
diff_inputs_fixture <- function(dir, types) {
  lib <- user_lean(dir)
  rec <- list(
    level = 2L,
    fn = "first",
    text = "r(first(...))",
    f = function(...) list(...)[[1L]],
    definition = if (length(types) == 1L) "Fixture.same" else "Fixture.firstOf",
    args = types,
    result = types[[1L]]
  )
  project <- check_project(lib)
  rel <- "Checks/Qdifffixture/Diff.lean"
  path <- file.path(project, rel)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  write_utf8(diff_lean_text(list(rec), lib, seed = 1L), path)
  out <- lake_run(lean_toolchain(), project, c("lean", rel))
  expect(
    identical(out$status, 0L),
    paste(c("Lean failed:", utils::tail(out$output, 40L)), collapse = "\n")
  )
  diff_read(out$output, list(rec))[[1L]]
}
